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

    this.colourScheme = window.matchMedia("(prefers-color-scheme: dark)")
    this.applyThemeColours = this.applyThemeColours.bind(this)
    this.colourScheme.addEventListener("change", this.applyThemeColours)
  }

  disconnect() {
    document.removeEventListener("turbo:load", this.redrawIfMoved)
    this.colourScheme?.removeEventListener("change", this.applyThemeColours)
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

    const colours = this.themeColours()
    const writer = HanziWriter.create(element, element.dataset.character, {
      width: 192,
      height: 192,
      padding: 12,
      showCharacter: false,
      showOutline: true,
      strokeColor: colours.ink,
      outlineColor: colours.ruleFaint,
      highlightColor: colours.accent,
      strokeAnimationSpeed: 1.2,
      delayBetweenStrokes: 180,
      strokeFadeDuration: 0,
      charDataLoader() {
        return payload
      }
    })

    return { writer, payload }
  }

  // Follow a switch between light and dark mode while the page is open.
  applyThemeColours() {
    const colours = this.themeColours()

    this.writerRecords.forEach(({ writer }) => {
      writer.updateColor?.("strokeColor", colours.ink)
      writer.updateColor?.("outlineColor", colours.ruleFaint)
      writer.updateColor?.("highlightColor", colours.accent)
    })
  }

  // Read the house colour tokens so strokes follow light and dark mode.
  themeColours() {
    const style = getComputedStyle(document.documentElement)
    const token = (name, fallback) => style.getPropertyValue(name).trim() || fallback

    return {
      ink: token("--ink", "#111111"),
      ruleFaint: token("--rule-faint", "#c5ccd6"),
      accent: token("--accent", "#2b4fb8")
    }
  }
}
