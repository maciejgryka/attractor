defmodule Attractor.LLM.UsageTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.Usage

  describe "add/2" do
    test "sums integer fields" do
      a = %Usage{input_tokens: 10, output_tokens: 20, total_tokens: 30}
      b = %Usage{input_tokens: 5, output_tokens: 15, total_tokens: 20}

      result = Usage.add(a, b)

      assert result.input_tokens == 15
      assert result.output_tokens == 35
      assert result.total_tokens == 50
    end

    test "handles optional fields: both nil stays nil" do
      a = %Usage{input_tokens: 10, output_tokens: 20, total_tokens: 30}
      b = %Usage{input_tokens: 5, output_tokens: 15, total_tokens: 20}

      result = Usage.add(a, b)

      assert result.reasoning_tokens == nil
      assert result.cache_read_tokens == nil
    end

    test "handles optional fields: one nil, one present" do
      a = %Usage{input_tokens: 10, output_tokens: 20, total_tokens: 30, reasoning_tokens: 5}
      b = %Usage{input_tokens: 5, output_tokens: 15, total_tokens: 20}

      result = Usage.add(a, b)

      assert result.reasoning_tokens == 5
    end

    test "handles optional fields: both present" do
      a = %Usage{input_tokens: 10, output_tokens: 20, total_tokens: 30, cache_read_tokens: 100}
      b = %Usage{input_tokens: 5, output_tokens: 15, total_tokens: 20, cache_read_tokens: 50}

      result = Usage.add(a, b)

      assert result.cache_read_tokens == 150
    end
  end
end
