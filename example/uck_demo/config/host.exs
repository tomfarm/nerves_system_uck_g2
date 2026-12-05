import Config

# Add configuration that is only needed when running on the host here.

config :nerves_runtime,
  kv_backend:
    {Nerves.Runtime.KVBackend.InMemory,
     contents: %{
       # The KV store on Nerves systems is typically read from UBoot-env, but
       # this allows us to use a pre-populated InMemory store when running on
       # host for development and testing.
       #
       # https://nerves-runtime.hexdocs.pm/readme.html#using-nerves_runtime-in-tests
       # https://nerves-runtime.hexdocs.pm/readme.html#nerves-system-and-firmware-metadata

       "nerves_fw_active" => "a",
       "a.nerves_fw_architecture" => "generic",
       "a.nerves_fw_description" => "N/A",
       "a.nerves_fw_platform" => "host",
       "a.nerves_fw_version" => "0.0.0"
     }}

config :uck_demo, UckDemoWeb.Endpoint, http: [ip: {127, 0, 0, 1}, port: 4010]

config :uck_demo,
  leds_path: Path.expand("../_build/fake_hw/leds", __DIR__),
  framebuffer: Path.expand("../_build/fake_hw/fb0", __DIR__),
  data_dir: Path.expand("../_build/fake_hw", __DIR__)
