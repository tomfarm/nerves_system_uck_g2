defmodule UckDemo.Display do
  @moduledoc """
  Text on the 160×60 front OLED. Renders lines with a console bitmap font,
  centred, into the RGB565 framebuffer of the `fb_sp8110` driver; the panel
  shows 16 grey levels, so lit pixels are written as white. The current
  picture is broadcast on the `"display"` PubSub topic.
  """
  use GenServer

  alias UckDemo.Font

  @width 160
  @height 60

  @type state :: %{text: String.t(), size: Font.size(), bitmap: binary()}

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  @doc "Shows `text` (one line per `\\n`) in the given font size."
  @spec show(String.t(), Font.size()) :: :ok
  def show(text, size), do: GenServer.call(__MODULE__, {:show, text, size})

  @doc "The text, size and 1-byte-per-pixel bitmap on the panel."
  @spec current() :: state()
  def current, do: GenServer.call(__MODULE__, :current)

  @doc "How many lines and characters per line fit in `size`."
  @spec capacity(Font.size()) :: {pos_integer(), pos_integer()}
  def capacity(size) do
    {w, h} = Font.dimensions(size)
    {div(@height, h), div(@width, w)}
  end

  def width, do: @width
  def height, do: @height

  @impl true
  def init(:ok) do
    {:ok, draw(%{text: "Hello from\nNerves", size: :medium, bitmap: <<>>})}
  end

  @impl true
  def handle_call({:show, text, size}, _from, state) do
    state = draw(%{state | text: text, size: size})
    Phoenix.PubSub.broadcast(UckDemo.PubSub, "display", {:display, state})
    {:reply, :ok, state}
  end

  def handle_call(:current, _from, state), do: {:reply, state, state}

  defp draw(%{text: text, size: size} = state) do
    bitmap = render(text, size)
    write_framebuffer(bitmap)
    %{state | bitmap: bitmap}
  end

  defp render(text, size) do
    {glyph_w, glyph_h} = Font.dimensions(size)
    {max_lines, max_cols} = capacity(size)

    lines =
      text
      |> String.split("\n")
      |> Enum.take(max_lines)
      |> Enum.map(&(&1 |> String.to_charlist() |> Enum.take(max_cols)))

    top = div(@height - length(lines) * glyph_h, 2)

    lit =
      for {line, row} <- Enum.with_index(lines),
          left = div(@width - length(line) * glyph_w, 2),
          {char, col} <- Enum.with_index(line),
          {x, y} <- Font.pixels(size, char),
          into: MapSet.new(),
          do: {left + col * glyph_w + x, top + row * glyph_h + y}

    for y <- 0..(@height - 1), x <- 0..(@width - 1), into: <<>> do
      if MapSet.member?(lit, {x, y}), do: <<1>>, else: <<0>>
    end
  end

  defp write_framebuffer(bitmap) do
    frame =
      for <<pixel <- bitmap>>, into: <<>>, do: if(pixel == 1, do: <<0xFF, 0xFF>>, else: <<0, 0>>)

    File.write(Application.fetch_env!(:uck_demo, :framebuffer), frame)
  end
end
