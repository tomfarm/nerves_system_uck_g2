defmodule UckDemoWeb.Layouts do
  use Phoenix.Component

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="de">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="csrf-token" content={Phoenix.Controller.get_csrf_token()} />
        <title>Cloud Key · Nerves</title>
        <link rel="stylesheet" href="/app.css" />
        <script defer src="/js/phoenix.min.js"></script>
        <script defer src="/js/phoenix_live_view.min.js"></script>
        <script defer src="/app.js"></script>
      </head>
      <body>
        {@inner_content}
      </body>
    </html>
    """
  end
end

defmodule UckDemoWeb.ErrorHTML do
  def render(template, _assigns), do: Phoenix.Controller.status_message_from_template(template)
end
