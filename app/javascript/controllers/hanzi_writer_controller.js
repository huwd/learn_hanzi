import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["canvas"]
  static values = { mode: String }

  connect() {
    this.playbackToken = 0
    this.writerRecords = []

    if (!window.HanziWriter) {
      return
    }

    this.drawWriters()

    this.redrawIfMoved = this.redrawIfMoved.bind(this)
    document.addEventListener("turbo:load", this.redrawIfMoved)
  }

  disconnect() {
    document.removeEventListener("turbo:load", this.redrawIfMoved)
    this.teardownWriters()
  }

  drawWriters() {
    this.drawnAt = this.pageUrl()
    this.writerRecords = this.canvasTargets.map((element) => this.buildWriter(element))
    this.startMode()
  }

  teardownWriters() {
    this.playbackToken += 1
    this.writerRecords.forEach(({ writer }) => {
      writer.cancelQuiz?.()
      writer.destroy?.()
    })
    this.writerRecords = []
  }

  // hanzi-writer clips each animated stroke with
  // clip-path: url("<page URL>#mask-n"), using the URL at the moment it draws.
  // After a redirect, Turbo renders the new page before it updates the
  // address bar, so writers drawn during that render point their masks at
  // the old URL, where the browser cannot find them, and the strokes show
  // unclipped. turbo:load fires once the URL is final: redraw if it moved.
  redrawIfMoved() {
    if (this.pageUrl() === this.drawnAt) return

    this.teardownWriters()
    this.canvasTargets.forEach((element) => element.replaceChildren())
    this.drawWriters()
  }

  pageUrl() {
    return window.location.href.replace(/#[^#]*$/, "")
  }

  async replay() {
    const token = ++this.playbackToken

    for (const { writer } of this.writerRecords) {
      writer.cancelQuiz?.()
      writer.hideCharacter?.({ duration: 0 })
      writer.showOutline?.({ duration: 0 })
    }

    for (const { writer } of this.writerRecords) {
      if (token !== this.playbackToken) return

      await writer.animateCharacter()
    }
  }

  startMode() {
    if (this.modeValue === "quiz") {
      this.writerRecords.forEach(({ writer }) => writer.quiz())
      return
    }

    this.replay()
  }

  buildWriter(element) {
    const HanziWriter = window.HanziWriter

    const payload = {
      strokes: JSON.parse(element.dataset.strokes),
      medians: JSON.parse(element.dataset.medians)
    }

    const writer = HanziWriter.create(element, element.dataset.character, {
      width: 192,
      height: 192,
      padding: 12,
      showCharacter: false,
      showOutline: true,
      strokeColor: "#f8fafc",
      outlineColor: "#6b7280",
      highlightColor: "#f8fafc",
      strokeAnimationSpeed: 1.2,
      delayBetweenStrokes: 180,
      strokeFadeDuration: 0,
      charDataLoader() {
        return payload
      }
    })

    return { writer, payload }
  }
}
