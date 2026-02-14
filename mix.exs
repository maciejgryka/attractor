defmodule Attractor.MixProject do
  use Mix.Project

  def project do
    [
      app: :attractor,
      version: "0.1.0",
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      elixirc_paths: elixirc_paths(Mix.env())
    ]
  end

  def application do
    [
      extra_applications: [:logger],
      mod: {Attractor.Application, []}
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:req, "~> 0.5"},
      {:jason, "~> 1.4"},
      {:nimble_parsec, "~> 1.4"},
      {:ex_json_schema, "~> 0.10"},
      {:phoenix_pubsub, "~> 2.1"},
      {:quokka, "~> 2.12", only: [:dev, :test], runtime: false}
    ]
  end
end
