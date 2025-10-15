defmodule RedisSessions.ClientGetTimeoutTest do
  use ExUnit.Case, async: false
  import ExUnit.CaptureLog
  require Logger

  @moduletag :capture_log
  @session_token "q3uvHvVqEcnTAaIsWSkgAcvDSKsTyVyameD3s7TjBU1lMVeB3hW7bsgZitfoxqkr"
  @app "appname"
  @timeout 20_000

  setup do
    :meck.new(GenServer, [:no_link, :passthrough])
    on_exit(fn -> :meck.unload() end)
    :ok
  end

  describe "RedisSessions.Client.get/2" do
    test "get/2 calls GenServer.call with timeout and returns ok" do
      :meck.expect(GenServer, :call, fn
        RedisSessions.Client,
        {:get, {@app, @session_token, false}}, @timeout ->
          {:ok, %{id: "foo", app: @app, token: @session_token}}
        end)

      assert {:ok, %{id: "foo"}} = RedisSessions.Client.get(@app, @session_token)
      assert :meck.validate(GenServer)
    end
  end

  describe "RedisSessions.Client.get/2 simulates a GenServer.call timing out by exceeding the provided timeout" do
    test "captures the exit and logs the timeout in the validate=false path" do
      :meck.expect(GenServer, :call, fn
        RedisSessions.Client,
        {:get, {@app, @session_token, false}},
        @timeout ->
          send(self(), :timeout_simulado)
          Process.sleep(@timeout + 300)
          exit({:timeout, {GenServer, :call,
            [RedisSessions.Client, {:get, {@app, @session_token, false}}, @timeout]}})

        mod, req, timeout ->
          :meck.passthrough([mod, req, timeout])
      end)

      initial_time = System.monotonic_time(:millisecond)

      log =
        capture_log(fn ->
          reason = catch_exit(RedisSessions.Client.get(@app, @session_token))
          Logger.error("EXIT_REASON=#{inspect(reason)}")
        end)

      final_time = System.monotonic_time(:millisecond)
      elapsed = final_time - initial_time
      assert_received :timeout_simulado

      assert log =~ "EXIT_REASON={:timeout"
      assert elapsed >= @timeout
      assert elapsed < @timeout + 2_000

      refute :meck.validate(GenServer)
    end
  end
end
