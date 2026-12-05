defmodule UckDemo.SystemInfo do
  @moduledoc "Facts about the running system for the web page and the BLE status."

  @doc "First non-loopback IPv4 address, or a placeholder."
  @spec ipv4() :: String.t()
  def ipv4 do
    {:ok, interfaces} = :inet.getifaddrs()

    interfaces
    |> Enum.flat_map(fn {_name, opts} -> Keyword.get_values(opts, :addr) end)
    |> Enum.find(&match?({a, _, _, _} when a != 127, &1))
    |> case do
      nil -> "keine IPv4"
      addr -> addr |> :inet.ntoa() |> to_string()
    end
  end
end
