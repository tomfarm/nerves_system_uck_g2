defmodule UckDemo.Disk do
  @moduledoc """
  The SATA disk of the Cloud Key Gen2 Plus. Waits up to 30 s for `/dev/sda`
  on the hub port of the SATA bridge, then mounts a whole-disk f2fs read-write
  at `/data/ssd` and ext4 partitions (as UniFi OS leaves them) read-only at
  `/data/ssd/<partition>`. Never formats. State changes go out on the `"disk"`
  PubSub topic.
  """
  use GenServer

  require Logger

  @disk "sda"
  @wait_seconds 30
  @mount_root "/data/ssd"
  # The SATA bridge sits on port 2 of the USB3 hub.
  @bridge_port "/2-1.2/"

  @type volume :: %{
          device: String.t(),
          fs: :f2fs | :ext4 | nil,
          size: non_neg_integer(),
          path: String.t() | nil,
          mode: :rw | :ro | nil,
          used: non_neg_integer() | nil,
          total: non_neg_integer() | nil,
          error: String.t() | nil
        }

  @type status ::
          %{state: :waiting | :absent}
          | %{state: :ready, size: non_neg_integer(), volumes: [volume()]}

  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  @doc "Current disk state, with live usage of the mounted volumes."
  @spec status() :: status()
  def status, do: GenServer.call(__MODULE__, :status)

  @impl true
  def init(:ok) do
    send(self(), {:wait, @wait_seconds})
    {:ok, %{state: :waiting}}
  end

  @impl true
  def handle_info({:wait, 0}, _state), do: {:noreply, publish(%{state: :absent})}

  def handle_info({:wait, seconds}, state) do
    if internal_disk?() do
      {:noreply, publish(attach())}
    else
      Process.send_after(self(), {:wait, seconds - 1}, 1000)
      {:noreply, state}
    end
  end

  @impl true
  def handle_call(:status, _from, state), do: {:reply, with_usage(state), state}

  defp internal_disk? do
    case File.read_link("/sys/block/#{@disk}") do
      {:ok, target} -> String.contains?(target, @bridge_port)
      {:error, _reason} -> false
    end
  end

  defp attach do
    whole = volume(@disk)

    volumes =
      case whole.fs do
        :f2fs -> [mount(whole, @mount_root, :rw)]
        _other -> Enum.map(partitions(), &mount_partition/1)
      end

    %{state: :ready, size: whole.size, volumes: volumes}
  end

  defp mount_partition(%{fs: :ext4, device: device} = volume),
    do: mount(volume, Path.join(@mount_root, device), :ro)

  defp mount_partition(volume), do: volume

  defp partitions do
    "/sys/block/#{@disk}/#{@disk}*"
    |> Path.wildcard()
    |> Enum.map(&Path.basename/1)
    |> Enum.sort()
    |> Enum.map(&volume/1)
  end

  defp volume(device) do
    %{
      device: device,
      fs: filesystem("/dev/#{device}"),
      size: sectors(device) * 512,
      path: nil,
      mode: nil,
      used: nil,
      total: nil,
      error: nil
    }
  end

  defp sectors(@disk), do: read_integer("/sys/block/#{@disk}/size")
  defp sectors(part), do: read_integer("/sys/block/#{@disk}/#{part}/size")

  # f2fs: magic 0xF2F52010 at byte 1024; ext2/3/4: 0xEF53 at byte 1080.
  defp filesystem(dev) do
    case File.open(dev, [:read, :binary, :raw], &:file.pread(&1, 1024, 64)) do
      {:ok, {:ok, <<0x10, 0x20, 0xF5, 0xF2, _::binary>>}} ->
        :f2fs

      {:ok, {:ok, <<_::binary-size(56), 0x53, 0xEF, _::binary>>}} ->
        :ext4

      _other ->
        nil
    end
  end

  defp mount(volume, path, mode) do
    dev = "/dev/#{volume.device}"
    File.mkdir_p!(path)

    case mounted_at(dev) do
      ^path -> %{volume | path: path, mode: mode}
      nil -> run_mount(volume, dev, path, mode)
      other -> %{volume | path: other, mode: mode}
    end
  end

  defp run_mount(volume, dev, path, mode) do
    case System.cmd("mount", ["-t", to_string(volume.fs), "-o", mount_opts(mode), dev, path],
           stderr_to_stdout: true
         ) do
      {_out, 0} ->
        Logger.info("Disk: mounted #{dev} at #{path} (#{mode})")
        %{volume | path: path, mode: mode}

      {out, _code} ->
        Logger.warning("Disk: mount #{dev} failed: #{String.trim(out)}")
        %{volume | error: String.trim(out)}
    end
  end

  # noload: ext4 read-only without replaying the journal.
  defp mount_opts(:ro), do: "ro,noload"
  defp mount_opts(:rw), do: "noatime"

  defp mounted_at(dev) do
    "/proc/mounts"
    |> File.read!()
    |> String.split("\n")
    |> Enum.find_value(fn line ->
      case String.split(line, " ") do
        [^dev, path | _rest] -> path
        _other -> nil
      end
    end)
  end

  defp with_usage(%{state: :ready, volumes: volumes} = state),
    do: %{state | volumes: Enum.map(volumes, &usage/1)}

  defp with_usage(state), do: state

  defp usage(%{path: nil} = volume), do: volume

  defp usage(%{path: path} = volume) do
    with {out, 0} <- System.cmd("df", ["-k", path]),
         [_header, line | _rest] <- String.split(out, "\n", trim: true),
         [_fs, total, used | _rest] <- String.split(line) do
      %{volume | total: String.to_integer(total) * 1024, used: String.to_integer(used) * 1024}
    else
      _other -> volume
    end
  end

  defp read_integer(path), do: path |> File.read!() |> String.trim() |> String.to_integer()

  defp publish(state) do
    Phoenix.PubSub.broadcast(UckDemo.PubSub, "disk", {:disk, with_usage(state)})
    state
  end
end
