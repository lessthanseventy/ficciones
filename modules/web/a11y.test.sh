#!/usr/bin/env bash
# modules/web: home.localhost and a project page, loaded in a real browser through the proxy once per
# palette (that palette's web.css as the served theme), pass axe-core (WCAG 2.1 AA) at 1280 and 390 wide.
# Needs node, mise's Elixir and the Playwright chromium; the scan is modules/web/a11y (excessibility).
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
# shellcheck source=web-fixture.sh
. "$here/web-fixture.sh"

cd "$here/a11y" || exit 1
mise exec -- mix deps.get >/dev/null || exit 1
assets=deps/excessibility/assets
npm install --silent --no-audit --no-fund --prefix "$assets" || exit 1
npx --prefix "$assets" playwright install chromium >/dev/null || exit 1

themes=$(nix eval --raw --impure --expr 'builtins.concatStringsSep " " (builtins.attrNames (import '"$root"'/modules/desktop/theme/palettes))') || exit 1
bad=0
for p in $themes; do
	nix eval --raw --impure --expr '
		let lib = (builtins.getFlake "'"$root"'").inputs.nixpkgs.lib;
		in (import '"$root"'/modules/desktop/theme/render.nix { inherit lib; palette = (import '"$root"'/modules/desktop/theme/palettes).'"$p"'; }).webCss' >"$t/theme/web.css" || exit 1
	mise exec -- mix run scan.exs "$p" \
		"http://home.localhost:$port/" "#count:not(:empty)" \
		"http://quiet.localhost:$port/" "#rows section" || bad=1
done

[ $bad = 0 ] || {
	sed -n '1,40p' "$t/proxy.log"
	exit 1
}
echo "web-a11y: home.localhost and a project page pass axe at 1280 and 390 wide in every palette"
