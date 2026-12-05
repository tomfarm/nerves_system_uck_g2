# This file is responsible for configuring your application and its
# dependencies.
#
# This configuration file is loaded before any dependency and is restricted to
# this project.
import Config

# Enable the Nerves integration with Mix
Application.start(:nerves_bootstrap)

# Customize non-Elixir parts of the firmware. See
# https://nerves.hexdocs.pm/advanced-configuration.html for details.

config :nerves, :firmware, rootfs_overlay: "rootfs_overlay"

# Set the SOURCE_DATE_EPOCH date for reproducible builds.
# See https://reproducible-builds.org/docs/source-date-epoch/ for more information

config :nerves, source_date_epoch: "1796492669"

config :phoenix, :json_library, Jason

config :uck_demo, UckDemoWeb.Endpoint,
  adapter: Bandit.PhoenixAdapter,
  url: [host: "localhost"],
  render_errors: [formats: [html: UckDemoWeb.ErrorHTML], layout: false],
  pubsub_server: UckDemo.PubSub,
  live_view: [signing_salt: "uck-g2-live"],
  # The panel is reached by IP or mDNS name, so no fixed origin.
  check_origin: false,
  server: true

if Mix.target() == :host do
  import_config "host.exs"
else
  import_config "target.exs"
end

config :blue_heron,
  transport: [module: BlueHeron.HCI.Transport.HCISocket, device: 0],
  smp: [io_handler: UckDemo.BlePairing]
