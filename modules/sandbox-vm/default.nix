# The guest under `mise run sandbox` (scripts/sandbox-vm.sh): systemd, one lingering user, a chosen
# Erlang/Elixir, gcc, make and openssl. It has no desktop, no swap, no 9p/virtiofs share (the store is
# an image) and no route out except the host's allowlisting proxy. The input arrives as a tar on one
# read-only disk and the results leave as a tar on another.
{
  beamPackages,
  lib,
  memMiB,
  modulesPath,
  pkgs,
  ...
}:
let
  user = "sandbox";
  home = "/home/${user}";
  proxy = "http://10.0.2.100:3128";

  # `step NAME cmd...` runs one command and records stdout, stderr, exit status, wall and CPU seconds
  # and peak RSS under results/steps/NAME. Its own status is the command's.
  step = pkgs.writeShellScriptBin "step" ''
    set -u
    name=$1
    shift
    d=${home}/results/steps/$name
    mkdir -p "$d"
    printf '%s\n' "$*" >"$d/cmd"
    set +e
    ${pkgs.time}/bin/time -f '%e %U %S %M' -o "$d/time" "$@" >"$d/stdout" 2>"$d/stderr"
    rc=$?
    echo "$rc" >"$d/exit"
    exit "$rc"
  '';

  job = pkgs.writeShellScript "sandbox-job" ''
    set -u
    export PATH=/run/current-system/sw/bin:$PATH
    export HTTPS_PROXY=${proxy} https_proxy=${proxy} HEX_HTTP_CONCURRENCY=1
    export MIX_HOME=${home}/.mix HEX_HOME=${home}/.hex
    cd ${home}/work
    mkdir -p ${home}/results
    step script bash "./$(cat ${home}/script-name)"
    echo $? >${home}/results/exit
  '';

  runner = pkgs.writeShellScript "sandbox-run" ''
    set -u
    export PATH=/run/current-system/sw/bin:$PATH
    in=/dev/disk/by-id/virtio-in out=/dev/disk/by-id/virtio-out
    install -d -o ${user} ${home}/work ${home}/results
    tar -xf "$in" -C ${home}/work
    chown -R ${user}: ${home}/work
    cp ${home}/work/.sandbox-script ${home}/script-name && rm ${home}/work/.sandbox-script
    chown ${user}: ${home}/script-name
    systemctl start user@1000.service
    systemd-run --machine=${user}@.host --user --wait --pipe --quiet \
      --unit=sandbox-job ${job} >${home}/results/job.log 2>&1
    echo $? >${home}/results/job-status
    res=${home}/results
    cat /sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/memory.peak >$res/peak-memory-bytes 2>/dev/null
    grep MemTotal /proc/meminfo >$res/guest-memory
    swapon --show | wc -l >$res/swap-lines
    journalctl -k --no-pager >$res/kernel.log 2>&1
    journalctl _UID=1000 --no-pager >$res/user-journal.log 2>&1
    journalctl --no-pager -u 'user@1000.service' >>$res/user-journal.log 2>&1
    grep -hE 'invoked oom-killer|Memory cgroup out of memory|Out of memory:|oom-kill:|Killed process|result .oom-kill' \
      $res/kernel.log $res/user-journal.log >$res/oom.txt
    tar -C $res -cf "$out" .
    sync
    systemctl poweroff
  '';
in
{
  imports = [ "${modulesPath}/virtualisation/qemu-vm.nix" ];

  networking = {
    hostName = "sandbox";
    useDHCP = true;
    firewall.enable = false;
  };
  system.stateVersion = "25.05";
  documentation.enable = false;
  # nothing about the input may leave: no resolver beyond the proxy, no time sync, no updates
  services.timesyncd.enable = false;
  nix.enable = false;
  systemd.oomd.enable = false;

  virtualisation = {
    memorySize = memMiB;
    cores = 4;
    diskSize = 4096;
    graphics = false;
    sharedDirectories = lib.mkForce { };
    useNixStoreImage = true;
    writableStore = false;
    restrictNetwork = true;
    qemu.enableSharedMemory = false;
    qemu.options = [ "-nographic" ];
    qemu.drives = [
      {
        name = "in";
        file = ''"$SANDBOX_IN"'';
        driveExtraOpts = {
          format = "raw";
          readonly = "on";
        };
        deviceExtraOpts.serial = "in";
      }
      {
        name = "out";
        file = ''"$SANDBOX_OUT"'';
        driveExtraOpts.format = "raw";
        deviceExtraOpts.serial = "out";
      }
    ];
  };

  swapDevices = [ ];
  zramSwap.enable = false;

  users.users.${user} = {
    isNormalUser = true;
    uid = 1000;
    inherit home;
    linger = true;
    extraGroups = [ "systemd-journal" ];
  };
  # the user manager owns the memory controller so `systemd-run --user --scope -p MemoryMax=` works
  systemd.services."user@".serviceConfig.Delegate = "pids memory cpu io";

  environment.systemPackages = [
    beamPackages.erlang
    beamPackages.elixir
    step
    pkgs.gcc
    pkgs.gnumake
    pkgs.openssl
    pkgs.git
    pkgs.curl
    pkgs.gnutar
    pkgs.time
  ];
  environment.variables.ERL_AFLAGS = "-kernel shell_history disabled";

  systemd.services.sandbox-run = {
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = runner;
      StandardOutput = "journal+console";
      StandardError = "journal+console";
    };
  };
}
