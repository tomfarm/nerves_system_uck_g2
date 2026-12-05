defmodule UckDemo.Font do
  @moduledoc """
  Bitmap fonts from the Linux console (`lib/fonts`, GPL-2.0), 256 glyphs in
  code page 437 order. Glyph rows are stored MSB first, padded to whole bytes.
  """

  @fonts %{small: {"6x10", 6, 10}, medium: {"8x16", 8, 16}, large: {"10x18", 10, 18}}

  @data Map.new(@fonts, fn {size, {name, width, height}} ->
          path = Path.expand("../../priv/fonts/font_#{name}.bin", __DIR__)
          @external_resource path
          {size, {width, height, File.read!(path)}}
        end)

  # Characters outside ASCII that code page 437 has glyphs for.
  @cp437 %{
    ?Ä => 0x8E,
    ?Ö => 0x99,
    ?Ü => 0x9A,
    ?ä => 0x84,
    ?ö => 0x94,
    ?ü => 0x81,
    ?ß => 0xE1,
    ?é => 0x82,
    ?è => 0x8A,
    ?à => 0x85,
    ?° => 0xF8,
    ?µ => 0xE6,
    ?± => 0xF1,
    ?² => 0xFD
  }

  @type size :: :small | :medium | :large

  @doc "Font sizes in rendering order."
  @spec sizes() :: [size()]
  def sizes, do: [:small, :medium, :large]

  @doc "Glyph width and height in pixels."
  @spec dimensions(size()) :: {pos_integer(), pos_integer()}
  def dimensions(size) do
    {width, height, _data} = Map.fetch!(@data, size)
    {width, height}
  end

  @doc """
  Pixel coordinates `{x, y}` that are lit for `char`, relative to the glyph's
  top left corner.
  """
  @spec pixels(size(), char()) :: [{non_neg_integer(), non_neg_integer()}]
  def pixels(size, char) do
    {width, height, data} = Map.fetch!(@data, size)
    bytes_per_row = div(width + 7, 8)
    glyph = binary_part(data, code(char) * height * bytes_per_row, height * bytes_per_row)

    for y <- 0..(height - 1),
        x <- 0..(width - 1),
        lit?(glyph, bytes_per_row, x, y),
        do: {x, y}
  end

  defp lit?(glyph, bytes_per_row, x, y) do
    byte = :binary.at(glyph, y * bytes_per_row + div(x, 8))
    Bitwise.band(byte, Bitwise.bsl(1, 7 - rem(x, 8))) != 0
  end

  defp code(char) when char in 32..126, do: char
  defp code(char), do: Map.get(@cp437, char, ??)
end
