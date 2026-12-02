echo hello from the guest
systemd-run --user --scope -p MemoryMax=2G -p MemorySwapMax=0 \
	elixir -e 'IO.inspect byte_size(:binary.copy(<<1>>, 3_000_000_000))' || echo "scope rc=$?"
curl -sS -m 10 https://example.com >/dev/null || echo "curl rc=$?"
step hex-install mix local.hex --force
step hex-info mix hex.info jason
echo "hex-info rc=$(cat "$HOME/results/steps/hex-info/exit")"
exit 3
