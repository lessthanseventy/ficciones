defmodule WebA11y.MixProject do
  use Mix.Project

  def project do
    [app: :web_a11y, version: "0.1.0", elixir: "~> 1.18", start_permanent: false, deps: deps()]
  end

  def application, do: [extra_applications: [:logger]]

  defp deps, do: [{:excessibility, "== 0.24.0"}]
end
