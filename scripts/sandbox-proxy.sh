#!/usr/bin/env bash
# The guest's only way out (scripts/sandbox-vm.sh): qemu runs this per connection from a guestfwd, the
# connection on stdio. An HTTP CONNECT to an allowed host on 443 is tunnelled; anything else is refused.
# Each decision is appended to $SANDBOX_PROXY_LOG.
set -euo pipefail

allowed=" hex.pm repo.hex.pm builds.hex.pm "
log="${SANDBOX_PROXY_LOG:-/dev/null}"

IFS= read -r line || exit 0
while IFS= read -r header; do
	[ "$header" != $'\r' ] && [ -n "$header" ] || break
done
read -r method target _ <<<"$line"
host="${target%:*}"
port="${target##*:}"

if [ "$method" = CONNECT ] && [ "$port" = 443 ] && [[ "$allowed" == *" $host "* ]]; then
	echo "allow $target" >>"$log"
	printf 'HTTP/1.1 200 Connection established\r\n\r\n'
	exec socat - "TCP:$host:443"
fi
echo "deny $method $target" >>"$log"
printf 'HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n\r\n'
