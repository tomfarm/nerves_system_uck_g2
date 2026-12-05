defmodule UckDemo.BlePeripheral do
  @moduledoc """
  Makes the Cloud Key a Bluetooth LE peripheral named `UCK-<serial>` with one
  GATT service:

  * Display (write): UTF-8 text, shown on the front display
  * LEDs (write): two bytes, brightness of the blue and the white LED
  * Status (read): host name, IPv4 address and uptime as text

  Display and LEDs require an encrypted link, so the first write makes the
  phone ask for the pairing code that `UckDemo.BlePairing` shows on the
  display. Connections are broadcast on the `"ble_peripheral"` topic.
  """
  use GenServer

  require Logger

  alias BlueHeron.{AdvertisingData, Broadcaster, Peripheral}
  alias BlueHeron.GATT.{Characteristic, Service}
  alias BlueHeron.HCI.Event.{DisconnectionComplete, LEMeta}
  alias UckDemo.{Display, Leds}

  @service_uuid 0x1CC368C775054B63B575DF2E2F861AE0
  @display_uuid 0x43C31F1356D64348B8C20314FCBE4FE9
  @leds_uuid 0x2B49BDBCB9B7468A97A532FDCD5E522A
  @status_uuid 0x4C36322BFE2442AD920375B9581C2D16

  @read 0b0000_0010
  @write 0b0000_1000

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  @doc "Advertised name and whether a central is connected."
  @spec status() :: %{name: String.t(), advertising: boolean(), connected: boolean()}
  def status, do: GenServer.call(__MODULE__, :status)

  @impl true
  def init(:ok) do
    :ok = BlueHeron.Registry.subscribe()
    Enum.each(services(), &Peripheral.add_service/1)

    state = %{name: "UCK-" <> short_serial(), advertising: false, connected: false}
    {:ok, state, {:continue, :maybe_advertise}}
  end

  @impl true
  def handle_continue(:maybe_advertise, state) do
    case BlueHeron.HCI.Transport.setup_complete?() do
      true -> {:noreply, advertise(state)}
      false -> {:noreply, state}
    end
  end

  @impl true
  def handle_call(:status, _from, state), do: {:reply, state, state}

  @impl true
  def handle_info({:BLUETOOTH_EVENT_STATE, :HCI_STATE_WORKING}, state) do
    {:noreply, advertise(state)}
  end

  def handle_info({:HCI_EVENT_PACKET, %LEMeta.ConnectionComplete{}}, state) do
    {:noreply, connected(state, true)}
  end

  def handle_info({:HCI_EVENT_PACKET, %LEMeta.EnhancedConnectionCompleteV1{}}, state) do
    {:noreply, connected(state, true)}
  end

  def handle_info({:HCI_EVENT_PACKET, %DisconnectionComplete{}}, state) do
    {:noreply, connected(state, false)}
  end

  def handle_info({:HCI_EVENT_PACKET, _event}, state), do: {:noreply, state}
  def handle_info({:HCI_ACL_DATA_PACKET, _packet}, state), do: {:noreply, state}

  defp advertise(%{advertising: true} = state), do: state

  defp advertise(state) do
    flags = AdvertisingData.flags(le_general_discoverable_mode: true, br_edr_not_supported: true)
    uuids = AdvertisingData.incomplete_list_of_service_uuids([@service_uuid])
    long_name = "Cloud Key " <> host_name()

    # 100 to 150 ms, so a phone finds the device within a second.
    with :ok <-
           Broadcaster.set_advertising_parameters(
             advertising_interval_min: 0x00A0,
             advertising_interval_max: 0x00F0
           ),
         :ok <-
           Broadcaster.set_advertising_data(
             flags <> uuids <> AdvertisingData.short_name(state.name)
           ),
         :ok <- Broadcaster.set_scan_response_data(AdvertisingData.complete_name(long_name)),
         :ok <- Broadcaster.start_advertising() do
      Logger.info("BLE advertising as #{state.name}")
      broadcast(%{state | advertising: true})
    else
      error ->
        Logger.warning("BLE advertising did not start: #{inspect(error)}")
        state
    end
  end

  defp connected(state, connected), do: broadcast(%{state | connected: connected})

  defp broadcast(state) do
    Phoenix.PubSub.broadcast(UckDemo.PubSub, "ble_peripheral", {:peripheral, state})
    state
  end

  defp services do
    [
      Service.new(%{
        id: :gap,
        type: 0x1800,
        characteristics: [
          Characteristic.new(%{id: {:gap, :device_name}, type: 0x2A00, properties: @read}),
          Characteristic.new(%{id: {:gap, :appearance}, type: 0x2A01, properties: @read})
        ],
        read: fn
          {:gap, :device_name} -> "UCK-" <> short_serial()
          # Generic computer
          {:gap, :appearance} -> <<0x0080::little-16>>
        end
      }),
      Service.new(%{
        id: :gatt,
        type: 0x1801,
        characteristics: [
          Characteristic.new(%{
            id: {:gatt, :service_changed},
            type: 0x2A05,
            properties: 0b0010_0000
          })
        ]
      }),
      Service.new(%{
        id: :cloud_key,
        type: @service_uuid,
        characteristics: [
          Characteristic.new(%{
            id: {:cloud_key, :display},
            type: @display_uuid,
            properties: @write,
            permissions: [:write_auth]
          }),
          Characteristic.new(%{
            id: {:cloud_key, :leds},
            type: @leds_uuid,
            properties: @write,
            permissions: [:write_auth]
          }),
          Characteristic.new(%{id: {:cloud_key, :status}, type: @status_uuid, properties: @read})
        ],
        read: fn {:cloud_key, :status} -> status_text() end,
        write: &write/2
      })
    ]
  end

  defp write({:cloud_key, :display}, text) do
    Display.show(text, :medium)
  end

  defp write({:cloud_key, :leds}, <<blue, white>>) do
    Leds.set("blue", blue)
    Leds.set("white", white)
  end

  defp write({:cloud_key, :leds}, value) do
    Logger.warning("BLE LED write needs two bytes, got #{inspect(value)}")
  end

  defp status_text do
    {uptime_ms, _} = :erlang.statistics(:wall_clock)
    "#{host_name()} #{UckDemo.SystemInfo.ipv4()} up #{div(uptime_ms, 1000)} s"
  end

  defp host_name do
    {:ok, name} = :inet.gethostname()
    to_string(name)
  end

  defp short_serial do
    host_name() |> String.split("-") |> List.last()
  end
end
