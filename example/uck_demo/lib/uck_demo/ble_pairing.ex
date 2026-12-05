defmodule UckDemo.BlePairing do
  @moduledoc """
  BlueHeron security manager IO: shows the six-digit pairing code on the
  front display, where the phone owner reads it off, and reports the outcome
  there and on the `"ble_peripheral"` PubSub topic.
  """
  @behaviour BlueHeron.SMP.IOHandler

  alias UckDemo.Display

  @impl true
  def keyfile do
    {:ok, Path.join(Application.fetch_env!(:uck_demo, :data_dir), "blue_heron.term")}
  end

  @impl true
  def passkey(code) do
    Display.show("Bluetooth-Code\n#{code}", :medium)
    broadcast({:pairing, :passkey, code})
  end

  @impl true
  def status_update(:passkey), do: :ok

  def status_update(status) do
    Display.show(status_text(status), :medium)
    broadcast({:pairing, status, nil})
  end

  defp status_text(:success), do: "Gekoppelt"
  defp status_text(:passkey_mismatch), do: "Code falsch"
  defp status_text(_fail), do: "Kopplung\nfehlgeschlagen"

  defp broadcast(message), do: Phoenix.PubSub.broadcast(UckDemo.PubSub, "ble_peripheral", message)
end
