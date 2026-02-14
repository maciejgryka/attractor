defmodule Attractor.LLM.CatalogTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.Catalog

  describe "get_model_info/1" do
    test "finds a model by ID" do
      info = Catalog.get_model_info("claude-opus-4-6")
      assert info != nil
      assert info.id == "claude-opus-4-6"
      assert info.provider == "anthropic"
      assert info.supports_tools == true
    end

    test "finds a model by alias" do
      info = Catalog.get_model_info("sonnet")
      assert info != nil
      assert info.provider == "anthropic"
    end

    test "returns nil for unknown model" do
      assert Catalog.get_model_info("nonexistent-model") == nil
    end
  end

  describe "list_models/1" do
    test "returns all models when provider is nil" do
      models = Catalog.list_models(nil)
      refute Enum.empty?(models)
    end

    test "filters by provider" do
      models = Catalog.list_models("anthropic")
      refute Enum.empty?(models)
      assert Enum.all?(models, &(&1.provider == "anthropic"))
    end

    test "returns empty for unknown provider" do
      assert Catalog.list_models("unknown") == []
    end
  end

  describe "get_latest_model/2" do
    test "returns the latest model for a provider" do
      model = Catalog.get_latest_model("anthropic")
      assert model != nil
      assert model.provider == "anthropic"
    end

    test "filters by capability" do
      model = Catalog.get_latest_model("openai", "reasoning")
      assert model != nil
      assert model.supports_reasoning == true
    end

    test "returns nil for unknown provider" do
      assert Catalog.get_latest_model("unknown") == nil
    end
  end
end
