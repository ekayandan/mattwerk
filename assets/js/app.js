

import "phoenix_html"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/studio"
import topbar from "../vendor/topbar"

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks},
})

topbar.config({barColors: {0: "#29d"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// Booking feedback: confetti after booking.
const reducedMotion = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches

const burst = (nodes, ms) => {
  nodes.forEach(n => document.body.appendChild(n))
  setTimeout(() => nodes.forEach(n => n.remove()), ms)
}

window.addEventListener("phx:booked", _e => {
  if (reducedMotion()) return
  const colors = ["#047857", "#2563eb", "#b45309", "#b91c1c", "#7c3aed"]
  burst(Array.from({length: 40}, () => {
    const n = document.createElement("span")
    n.className = "fx-piece"
    n.setAttribute("aria-hidden", "true")
    n.style.left = Math.random() * 100 + "vw"
    n.style.width = n.style.height = 6 + Math.random() * 6 + "px"
    n.style.background = colors[Math.floor(Math.random() * colors.length)]
    n.style.setProperty("--fx-dur", 1.2 + Math.random() * 1 + "s")
    n.style.setProperty("--fx-rot", Math.random() * 720 + "deg")
    return n
  }), 2500)
})

liveSocket.connect()

window.liveSocket = liveSocket

if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    reloader.enableServerLogs()

    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}

