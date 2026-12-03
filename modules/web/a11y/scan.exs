# mix run scan.exs PALETTE URL WAIT_SELECTOR [URL WAIT_SELECTOR ...]
# Scans each live page with axe at the two widths and exits 1 on any violation. The pages draw
# themselves from JSON, so each waits for a selector that only exists once they have.
[palette | pages] = System.argv()

report = fn url, wait_for ->
  opts = [wait_for: wait_for, fallback: false, tags: ["wcag2a", "wcag2aa", "wcag21aa"]]

  case Excessibility.Scanner.scan_viewports(url, [{1280, 800}, {390, 800}], opts) do
    {:ok, %{results: results}} ->
      for %{viewport: {w, _}, violations: vs} <- results, v <- vs do
        targets = v.nodes |> Enum.flat_map(& &1.target) |> Enum.join(", ")
        "#{palette} #{url} #{w}px #{v.impact} #{v.id}: #{v.help} (#{targets})"
      end

    {:error, reason} ->
      ["#{palette} #{url}: scan failed: #{inspect(reason)}"]
  end
end

failures =
  pages |> Enum.chunk_every(2) |> Enum.flat_map(fn [url, wait_for] -> report.(url, wait_for) end)

Enum.each(failures, &IO.puts/1)
if failures != [], do: System.halt(1)
IO.puts("#{palette}: no violations")
