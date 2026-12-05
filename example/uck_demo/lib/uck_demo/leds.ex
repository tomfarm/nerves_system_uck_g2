defmodule UckDemo.Leds do
  @moduledoc """
  The two front LEDs, driven by the LP5562 through `/sys/class/leds`.
  Brightness changes are broadcast on the `"leds"` PubSub topic.
  """

  @names ~w(blue white)

  @type led :: %{name: String.t(), brightness: non_neg_integer(), max: pos_integer()}

  @doc "Current state of all front LEDs."
  @spec list() :: [led()]
  def list do
    Enum.map(@names, fn name ->
      %{
        name: name,
        brightness: read(name, "brightness", 0),
        max: read(name, "max_brightness", 255)
      }
    end)
  end

  @doc "Sets the brightness of one LED, clamped to its maximum."
  @spec set(String.t(), integer()) :: :ok | {:error, term()}
  def set(name, value) when name in @names and is_integer(value) do
    max = read(name, "max_brightness", 255)

    with :ok <-
           File.write(path(name, "brightness"), Integer.to_string(value |> max(0) |> min(max))) do
      Phoenix.PubSub.broadcast(UckDemo.PubSub, "leds", {:leds, list()})
    end
  end

  defp read(name, attribute, default) do
    case File.read(path(name, attribute)) do
      {:ok, text} -> text |> String.trim() |> String.to_integer()
      {:error, _reason} -> default
    end
  end

  defp path(name, attribute) do
    Path.join([Application.fetch_env!(:uck_demo, :leds_path), name, attribute])
  end
end
