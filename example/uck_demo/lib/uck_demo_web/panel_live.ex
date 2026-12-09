defmodule UckDemoWeb.PanelLive do
  @moduledoc """
  Front panel remote: LED brightness, display text with a live preview, the
  SATA disk of the Plus and basic system facts. LED and display changes reach every open browser
  through PubSub.
  """
  use Phoenix.LiveView

  alias UckDemo.{Ble, BlePeripheral, Disk, Display, Font, Leds}

  @info_interval :timer.seconds(5)

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(UckDemo.PubSub, "leds")
      Phoenix.PubSub.subscribe(UckDemo.PubSub, "display")
      Phoenix.PubSub.subscribe(UckDemo.PubSub, "ble")
      Phoenix.PubSub.subscribe(UckDemo.PubSub, "ble_peripheral")
      Phoenix.PubSub.subscribe(UckDemo.PubSub, "disk")
      :timer.send_interval(@info_interval, :refresh_info)
    end

    display = Display.current()

    socket =
      socket
      |> assign(:leds, Leds.list())
      |> assign(:text, display.text)
      |> assign(:size, display.size)
      |> assign(:bitmap, display.bitmap)
      |> assign(:info, system_info())
      |> assign(:ble_scanning, Ble.ready?())
      |> assign(:ble_devices, Ble.devices())
      |> assign(:peripheral, BlePeripheral.status())
      |> assign(:pairing, nil)
      |> assign(:disk, Disk.status())

    {:ok, socket}
  end

  @impl true
  def handle_event("led", %{"name" => name, "value" => value}, socket) do
    {:noreply, set_led(socket, name, String.to_integer(value))}
  end

  def handle_event("led_set", %{"name" => name, "value" => value}, socket) do
    {:noreply, set_led(socket, name, String.to_integer(value))}
  end

  def handle_event("display", %{"text" => text, "size" => size}, socket) do
    :ok = Display.show(text, String.to_existing_atom(size))
    {:noreply, assign(socket, :text, text)}
  end

  def handle_event("show_ip", _params, socket) do
    :ok = Display.show("#{socket.assigns.info.hostname}\n#{socket.assigns.info.ip}", :small)
    {:noreply, socket}
  end

  def handle_event("clear", _params, socket) do
    :ok = Display.show("", socket.assigns.size)
    {:noreply, socket}
  end

  @impl true
  def handle_info({:leds, leds}, socket), do: {:noreply, assign(socket, :leds, leds)}

  def handle_info({:display, %{text: text, size: size, bitmap: bitmap}}, socket) do
    {:noreply, assign(socket, text: text, size: size, bitmap: bitmap)}
  end

  def handle_info({:ble, scanning, devices}, socket) do
    {:noreply, assign(socket, ble_scanning: scanning, ble_devices: devices)}
  end

  def handle_info({:peripheral, status}, socket),
    do: {:noreply, assign(socket, :peripheral, status)}

  def handle_info({:pairing, status, code}, socket) do
    {:noreply, assign(socket, :pairing, {status, code})}
  end

  def handle_info({:disk, disk}, socket), do: {:noreply, assign(socket, :disk, disk)}

  def handle_info(:refresh_info, socket),
    do: {:noreply, assign(socket, info: system_info(), disk: Disk.status())}

  defp set_led(socket, name, value) do
    case Leds.set(name, value) do
      :ok -> socket
      {:error, reason} -> put_flash(socket, :error, "LED #{name}: #{inspect(reason)}")
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main>
      <header>
        <h1>{@info.model}</h1>
        <p>Nerves · {@info.hostname} · {@info.ip}</p>
      </header>

      <p :if={msg = Phoenix.Flash.get(@flash, :error)} class="flash">{msg}</p>

      <section>
        <h2>Display</h2>
        <svg class="oled" viewBox={"0 0 #{Display.width()} #{Display.height()}"} shape-rendering="crispEdges">
          <rect width="100%" height="100%" fill="#000" />
          <rect :for={{x, y, w} <- runs(@bitmap)} x={x} y={y} width={w} height="1" fill="#e8f0ff" />
        </svg>

        <form phx-change="display" phx-submit="display">
          <textarea name="text" rows="4" phx-debounce="150" spellcheck="false">{@text}</textarea>
          <div class="row">
            <select name="size">
              <option :for={size <- Font.sizes()} value={size} selected={size == @size}>
                {size_label(size)}
              </option>
            </select>
            <button type="button" phx-click="show_ip">IP anzeigen</button>
            <button type="button" phx-click="clear">Leeren</button>
          </div>
        </form>
      </section>

      <section>
        <h2>LEDs</h2>
        <form :for={led <- @leds} class="led" phx-change="led">
          <input type="hidden" name="name" value={led.name} />
          <span class={"dot #{led.name}"} style={"opacity: #{0.15 + 0.85 * led.brightness / led.max}"}></span>
          <label>{led_label(led.name)}</label>
          <input type="range" name="value" min="0" max={led.max} value={led.brightness} phx-debounce="40" />
          <button type="button" phx-click="led_set" phx-value-name={led.name} phx-value-value="0">aus</button>
          <button type="button" phx-click="led_set" phx-value-name={led.name} phx-value-value={led.max}>an</button>
        </form>
      </section>

      <section>
        <h2>Bluetooth LE</h2>
        <p class="muted">
          {peripheral_text(@peripheral)}{pairing_text(@pairing)}
        </p>
        <p :if={!@ble_scanning} class="muted">Controller startet …</p>
        <p :if={@ble_scanning} class="muted">{length(@ble_devices)} Geräte in der letzten Minute</p>
        <table :if={@ble_devices != []} class="ble">
          <tr :for={d <- Enum.take(@ble_devices, 25)}>
            <td class="rssi">{d.rssi} dBm</td>
            <td><span class="bar" style={"width: #{rssi_width(d.rssi)}%"}></span></td>
            <td>{d.name || d.manufacturer || "–"}</td>
            <td class="addr">{d.address}</td>
          </tr>
        </table>
      </section>

      <section>
        <h2>SSD</h2>
        <p :if={@disk.state == :waiting} class="muted">Warte auf /dev/sda …</p>
        <p :if={@disk.state == :absent} class="muted">
          Keine SSD. Nur der Cloud Key Gen2 Plus hat einen SATA-Schacht, und die Platte läuft nur mit PoE.
        </p>
        <div :if={@disk.state == :ready}>
          <p class="muted">{format_bytes(@disk.size)} hinter der ASM1153E-Bridge</p>
          <table class="disk">
            <tr :for={v <- @disk.volumes}>
              <td class="addr">{v.device}</td>
              <td>{fs_label(v.fs)}</td>
              <td>{mount_label(v)}</td>
              <td :if={v.total}>
                <span class="bar" style={"width: #{usage_width(v)}%"}></span>
              </td>
              <td :if={v.total}>{format_bytes(v.used)} / {format_bytes(v.total)}</td>
            </tr>
          </table>
          <p :if={Enum.all?(@disk.volumes, &(&1.mode != :rw))} class="muted">
            Kein f2fs auf der ganzen Platte, daher nichts beschreibbar gemountet. Formatieren
            löscht alles: mkfs.f2fs -f -l ssd /dev/sda (siehe README).
          </p>
        </div>
      </section>

      <section>
        <h2>System</h2>

        <dl>
          <dt>Kernel</dt>
          <dd>{@info.kernel}</dd>
          <dt>Firmware-Slot</dt>
          <dd>{@info.slot}</dd>
          <dt>Laufzeit</dt>
          <dd>{@info.uptime}</dd>
          <dt>Speicher</dt>
          <dd>{@info.memory}</dd>
        </dl>
      </section>
    </main>
    """
  end

  defp peripheral_text(%{advertising: false}), do: "Nicht sichtbar"
  defp peripheral_text(%{name: name, connected: true}), do: "Sichtbar als #{name} · verbunden"
  defp peripheral_text(%{name: name}), do: "Sichtbar als #{name}"

  defp pairing_text(nil), do: ""
  defp pairing_text({:passkey, code}), do: " · Code #{code} am Display"
  defp pairing_text({:success, _}), do: " · gekoppelt"
  defp pairing_text({:passkey_mismatch, _}), do: " · Code falsch"
  defp pairing_text({_fail, _}), do: " · Kopplung fehlgeschlagen"

  # -100 dBm is the edge of reception, -40 dBm is right next to the antenna.
  defp rssi_width(rssi),
    do: rssi |> Kernel.+(100) |> Kernel.*(100) |> div(60) |> max(2) |> min(100)

  defp fs_label(nil), do: "–"
  defp fs_label(fs), do: to_string(fs)

  defp mount_label(%{error: error}) when is_binary(error), do: "Fehler: #{error}"
  defp mount_label(%{path: nil}), do: "nicht gemountet"
  defp mount_label(%{path: path, mode: :ro}), do: "#{path} (nur lesen)"
  defp mount_label(%{path: path}), do: path

  defp usage_width(%{used: used, total: total}), do: max(2, div(used * 100, max(total, 1)))

  defp format_bytes(bytes) when bytes >= 1_000_000_000,
    do: "#{Float.round(bytes / 1_000_000_000, 1)} GB"

  defp format_bytes(bytes), do: "#{div(bytes, 1_000_000)} MB"

  defp size_label(:small), do: "Klein (6 Zeilen)"
  defp size_label(:medium), do: "Mittel (3 Zeilen)"
  defp size_label(:large), do: "Groß (3 Zeilen)"

  defp led_label("blue"), do: "Blau"
  defp led_label("white"), do: "Weiß"

  # Horizontal runs of lit pixels as {x, y, width}, so the preview needs one
  # SVG rect per run instead of one per pixel.
  defp runs(bitmap) do
    width = Display.width()

    for {row, y} <-
          bitmap |> :binary.bin_to_list() |> Enum.chunk_every(width) |> Enum.with_index(),
        {x, w} <- row_runs(row),
        do: {x, y, w}
  end

  defp row_runs(row) do
    row
    |> Enum.with_index()
    |> Enum.chunk_by(fn {pixel, _x} -> pixel end)
    |> Enum.flat_map(fn
      [{1, x} | _] = run -> [{x, length(run)}]
      _ -> []
    end)
  end

  defp system_info do
    {:ok, hostname} = :inet.gethostname()
    {uptime_ms, _} = :erlang.statistics(:wall_clock)

    %{
      hostname: to_string(hostname),
      model: model(),
      ip: UckDemo.SystemInfo.ipv4(),
      kernel: kernel_release(),
      slot: Nerves.Runtime.KV.get("nerves_fw_active") || "–",
      uptime: format_uptime(div(uptime_ms, 1000)),
      memory: "#{div(:erlang.memory(:total), 1_048_576)} MB BEAM"
    }
  end

  defp model do
    case File.read("/proc/device-tree/model") do
      {:ok, model} ->
        model |> String.trim_trailing(<<0>>) |> String.replace_prefix("Ubiquiti ", "")

      {:error, _reason} ->
        "UniFi Cloud Key Gen2"
    end
  end

  defp kernel_release do
    case File.read("/proc/sys/kernel/osrelease") do
      {:ok, release} -> String.trim(release)
      {:error, _reason} -> :os.version() |> Tuple.to_list() |> Enum.join(".")
    end
  end

  defp format_uptime(seconds) do
    "#{div(seconds, 3600)} h #{rem(div(seconds, 60), 60)} min #{rem(seconds, 60)} s"
  end
end
