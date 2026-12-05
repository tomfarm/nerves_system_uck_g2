defmodule UckDemoWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :uck_demo

  @session_options [
    store: :cookie,
    key: "_uck_demo_key",
    signing_salt: "uck-g2-demo",
    same_site: "Lax"
  ]

  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]]

  # The LiveView client ships prebuilt in the Hex packages; no asset pipeline.
  plug Plug.Static, at: "/js", from: {:phoenix, "priv/static"}, only: ~w(phoenix.min.js)

  plug Plug.Static,
    at: "/js",
    from: {:phoenix_live_view, "priv/static"},
    only: ~w(phoenix_live_view.min.js)

  plug Plug.Static, at: "/", from: :uck_demo, only: ~w(app.css app.js)

  plug Plug.RequestId
  plug Plug.Parsers, parsers: [:urlencoded, :json], pass: ["*/*"], json_decoder: Jason
  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug UckDemoWeb.Router
end
