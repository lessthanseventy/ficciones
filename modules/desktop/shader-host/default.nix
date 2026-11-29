# shader-host: a GLSL fragment shader as a monitor's background layer (shader-host.c). The
# wrapper points glvnd at the compositor's mesa (/run/opengl-driver, modules/arch), as nix-gpu
# does for the shell, names a shipped shader by its name, and `--list` names them.
{
  stdenv,
  wayland,
  wayland-scanner,
  wayland-protocols,
  wlr-protocols,
  libglvnd,
}:

stdenv.mkDerivation {
  pname = "shader-host";
  version = "1";
  src = ./.;
  strictDeps = true;
  nativeBuildInputs = [ wayland-scanner ];
  buildInputs = [
    wayland
    libglvnd
  ];
  buildPhase = ''
    for x in ${wlr-protocols}/share/wlr-protocols/unstable/wlr-layer-shell-unstable-v1.xml \
             ${wayland-protocols}/share/wayland-protocols/stable/viewporter/viewporter.xml \
             ${wayland-protocols}/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml; do
      n=$(basename "$x" .xml)
      wayland-scanner client-header "$x" "$n-client-protocol.h"
      wayland-scanner private-code "$x" "$n-protocol.c"
    done
    $CC -O2 -Wall -Werror -Wno-unused-parameter -o shader-host shader-host.c *-protocol.c \
      -lwayland-client -lwayland-egl -lEGL -lGLESv2 -lm
  '';
  installPhase = ''
    install -Dm755 shader-host $out/libexec/shader-host
    install -Dm644 -t $out/share/shader-host shaders/*.frag
    mkdir -p $out/bin
    cat > $out/bin/shader-host <<SH
    #!${stdenv.shell}
    dir=$out/share/shader-host
    if [ "\''${1:-}" = --list ]; then
      for f in "\$dir"/*.frag; do basename "\$f" .frag; done
      exit 0
    fi
    gl=/run/opengl-driver
    export __EGL_VENDOR_LIBRARY_FILENAMES=\$gl/share/glvnd/egl_vendor.d/50_mesa.json
    export GBM_BACKENDS_PATH=\$gl/lib/gbm LIBGL_DRIVERS_PATH=\$gl/lib/dri
    output=\$1 shader=\$2
    shift 2
    case \$shader in */*) ;; *) shader=\$dir/\$shader.frag ;; esac
    exec $out/libexec/shader-host "\$output" "\$shader" "\$@"
    SH
    chmod +x $out/bin/shader-host
  '';
}
