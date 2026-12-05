// Connects the LiveView client; phoenix.min.js and phoenix_live_view.min.js
// load first and define window.Phoenix and window.LiveView.
window.addEventListener("DOMContentLoaded", () => {
  const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
  const liveSocket = new window.LiveView.LiveSocket("/live", window.Phoenix.Socket, {
    params: {_csrf_token: csrfToken}
  })
  liveSocket.connect()
  window.liveSocket = liveSocket
})
