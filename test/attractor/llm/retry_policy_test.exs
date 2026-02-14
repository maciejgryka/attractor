defmodule Attractor.LLM.RetryPolicyTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.RetryPolicy

  describe "delay_for_attempt/2" do
    test "calculates exponential backoff without jitter" do
      policy = %RetryPolicy{
        base_delay: 1.0,
        backoff_multiplier: 2.0,
        max_delay: 60.0,
        jitter: false
      }

      assert RetryPolicy.delay_for_attempt(policy, 0) == 1.0
      assert RetryPolicy.delay_for_attempt(policy, 1) == 2.0
      assert RetryPolicy.delay_for_attempt(policy, 2) == 4.0
      assert RetryPolicy.delay_for_attempt(policy, 3) == 8.0
    end

    test "respects max_delay" do
      policy = %RetryPolicy{
        base_delay: 1.0,
        backoff_multiplier: 2.0,
        max_delay: 5.0,
        jitter: false
      }

      assert RetryPolicy.delay_for_attempt(policy, 3) == 5.0
      assert RetryPolicy.delay_for_attempt(policy, 10) == 5.0
    end

    test "with jitter, delay is within expected range" do
      policy = %RetryPolicy{
        base_delay: 1.0,
        backoff_multiplier: 2.0,
        max_delay: 60.0,
        jitter: true
      }

      delay = RetryPolicy.delay_for_attempt(policy, 0)
      # With jitter: delay * (0.5 + rand(0..1)) so range is 0.5 to 2.0
      assert delay >= 0.5
      assert delay <= 2.0
    end
  end
end
