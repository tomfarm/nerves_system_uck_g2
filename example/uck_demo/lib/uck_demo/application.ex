defmodule UckDemo.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    # BlueHeron logs every HCI packet at debug level; a scan produces hundreds per second.
    Logger.put_module_level(BlueHeron.HCI.Transport, :info)

    # A fresh key per boot: sessions only need to survive one uptime.
    endpoint_config = Application.fetch_env!(:uck_demo, UckDemoWeb.Endpoint)

    Application.put_env(
      :uck_demo,
      UckDemoWeb.Endpoint,
      Keyword.put_new(
        endpoint_config,
        :secret_key_base,
        Base.encode64(:crypto.strong_rand_bytes(48))
      )
    )

    children = [
      {Phoenix.PubSub, name: UckDemo.PubSub},
      UckDemo.Display,
      UckDemo.Ble,
      UckDemo.BlePeripheral,
      UckDemo.Disk,
      UckDemoWeb.Endpoint
    ]

    with {:ok, pid} <-
           Supervisor.start_link(children, strategy: :one_for_one, name: UckDemo.Supervisor) do
      validate_firmware()
      # Blue front LED: the application runs.
      UckDemo.Leds.set("blue", 80)
      {:ok, pid}
    end
  end

  # Confirms a freshly installed firmware once the web UI runs, so lk2nd keeps
  # this slot instead of reverting on the next boot.
  if Mix.target() == :host do
    defp validate_firmware, do: :ok
  else
    defp validate_firmware, do: Nerves.Runtime.validate_firmware()
  end
end
