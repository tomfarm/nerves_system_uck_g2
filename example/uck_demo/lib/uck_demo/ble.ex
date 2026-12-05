defmodule UckDemo.Ble do
  @moduledoc """
  Bluetooth LE scanner on BlueHeron. Starts an active scan once BlueHeron
  has set up the controller, keeps the last advertisement per address and
  broadcasts the device list on the `"ble"` PubSub topic every two seconds.
  Devices silent for a minute drop out.
  """
  use GenServer

  require Logger

  alias BlueHeron.HCI.Command.LEController.{SetScanEnable, SetScanParameters}
  alias BlueHeron.HCI.Event.LEMeta.AdvertisingReport

  @publish_interval :timer.seconds(2)
  @max_age :timer.seconds(60)

  @type device :: %{
          address: String.t(),
          name: String.t() | nil,
          manufacturer: String.t() | nil,
          rssi: integer(),
          seen: integer()
        }

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  @doc "Devices heard in the last minute, strongest signal first."
  @spec devices() :: [device()]
  def devices, do: GenServer.call(__MODULE__, :devices)

  @doc "Whether the controller is set up and scanning."
  @spec scanning?() :: boolean()
  def scanning?, do: GenServer.call(__MODULE__, :scanning?)

  @impl true
  def init(:ok) do
    # The HCI user channel needs the kernel to let go of the controller.
    if System.find_executable("hciconfig"), do: System.cmd("hciconfig", ["hci0", "down"])

    :ok = BlueHeron.Registry.subscribe()
    :timer.send_interval(@publish_interval, :publish)
    {:ok, %{devices: %{}, scanning: false}, {:continue, :maybe_scan}}
  end

  @impl true
  def handle_continue(:maybe_scan, state) do
    case BlueHeron.HCI.Transport.setup_complete?() do
      true -> {:noreply, start_scan(state)}
      false -> {:noreply, state}
    end
  end

  @impl true
  def handle_call(:devices, _from, state), do: {:reply, sorted(state), state}
  def handle_call(:scanning?, _from, state), do: {:reply, state.scanning, state}

  @impl true
  def handle_info({:BLUETOOTH_EVENT_STATE, :HCI_STATE_WORKING}, state) do
    {:noreply, start_scan(state)}
  end

  def handle_info({:HCI_EVENT_PACKET, %AdvertisingReport{devices: reports}}, state) do
    now = System.monotonic_time(:millisecond)
    {:noreply, Enum.reduce(reports, state, &record(&1, &2, now))}
  end

  def handle_info({:HCI_EVENT_PACKET, _other}, state), do: {:noreply, state}
  def handle_info({:HCI_ACL_DATA_PACKET, _packet}, state), do: {:noreply, state}

  def handle_info(:publish, state) do
    cutoff = System.monotonic_time(:millisecond) - @max_age
    state = %{state | devices: Map.filter(state.devices, fn {_, d} -> d.seen >= cutoff end)}
    Phoenix.PubSub.broadcast(UckDemo.PubSub, "ble", {:ble, state.scanning, sorted(state)})
    {:noreply, state}
  end

  defp start_scan(%{scanning: true} = state), do: state

  defp start_scan(state) do
    # Active scan (type 1) asks for scan responses, which usually carry the name.
    params =
      SetScanParameters.new(le_scan_type: 0x01, le_scan_interval: 0x0060, le_scan_window: 0x0030)

    with {:ok, _} <- BlueHeron.HCI.Transport.send_hci(params),
         {:ok, _} <-
           BlueHeron.HCI.Transport.send_hci(
             SetScanEnable.new(le_scan_enable: true, filter_duplicates: false)
           ) do
      Logger.info("BLE scan started")
      %{state | scanning: true}
    else
      error ->
        Logger.warning("BLE scan did not start: #{inspect(error)}")
        state
    end
  end

  defp record(report, state, now) do
    address = format_address(report.address)
    previous = Map.get(state.devices, address, %{name: nil, manufacturer: nil})

    device = %{
      address: address,
      name: field(report.data, ["Complete Local Name", "Shortened Local Name"]) || previous.name,
      manufacturer: manufacturer(report.data) || previous.manufacturer,
      rssi: rssi(report.rss),
      seen: now
    }

    put_in(state, [:devices, address], device)
  end

  defp sorted(state), do: state.devices |> Map.values() |> Enum.sort_by(& &1.rssi, :desc)

  defp field(data, names) when is_list(data) do
    Enum.find_value(data, fn
      {name, value} when is_binary(value) -> if name in names, do: String.trim(value)
      _ -> nil
    end)
  end

  defp field(_data, _names), do: nil

  defp manufacturer(data) when is_list(data) do
    Enum.find_value(data, fn
      {"Manufacturer Specific Data", <<company::little-16, payload::binary>>} ->
        company_name(company, payload)

      {"Manufacturer Specific Data", {company, _payload}} when is_binary(company) ->
        company

      _ ->
        nil
    end)
  end

  defp manufacturer(_data), do: nil

  # Bluetooth SIG company identifiers seen most often around here.
  @companies %{
    0x0006 => "Microsoft",
    0x0059 => "Nordic Semiconductor",
    0x0075 => "Samsung",
    0x0087 => "Garmin",
    0x00E0 => "Google",
    0x0171 => "Amazon",
    0x02E5 => "Espressif",
    0x038F => "Xiaomi",
    0x0499 => "Ruuvi"
  }

  # Apple Continuity message types, the first byte after the company ID.
  @apple_types %{
    0x02 => "iBeacon",
    0x05 => "AirDrop",
    0x07 => "AirPods",
    0x09 => "AirPlay",
    0x0C => "Handoff",
    0x0F => "Nearby Action",
    0x10 => "Nearby Info",
    0x12 => "Find My"
  }

  defp company_name(0x004C, <<type, _rest::binary>>),
    do: "Apple " <> Map.get(@apple_types, type, "")

  defp company_name(0x004C, _payload), do: "Apple"

  defp company_name(id, _payload) do
    Map.get(
      @companies,
      id,
      "Hersteller 0x" <> String.pad_leading(Integer.to_string(id, 16), 4, "0")
    )
  end

  # The HCI event carries RSSI as a signed byte.

  defp rssi(value) when value > 127, do: value - 256
  defp rssi(value), do: value

  defp format_address(address) do
    <<address::48>>
    |> :binary.bin_to_list()
    |> Enum.map_join(":", &String.pad_leading(Integer.to_string(&1, 16), 2, "0"))
  end
end
