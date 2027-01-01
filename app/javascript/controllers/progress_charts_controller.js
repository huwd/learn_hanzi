import { Controller } from "@hotwired/stimulus"
import Chart from "chart.js"

// Colours come from the house tokens, so the charts follow light and dark
// mode. Each series sends a tone, 0 to 1: how strong a shade of the accent to
// fill with. Stacked tiers then read as one sequential scale, strongest at
// the bottom (Established), with no second hue to decode.

const verticalLinePlugin = {
  id: "verticalLine",
  afterDraw(chart) {
    const active = chart.tooltip._active
    if (!active?.length) return
    const { ctx, scales: { y } } = chart
    const x = active[0].element.x
    ctx.save()
    ctx.beginPath()
    ctx.moveTo(x, y.top)
    ctx.lineTo(x, y.bottom)
    ctx.lineWidth = 1
    ctx.strokeStyle = chart.options.plugins.verticalLine.colour
    ctx.setLineDash([4, 4])
    ctx.stroke()
    ctx.restore()
  }
}

export default class extends Controller {
  static targets = ["canvas", "summary"]
  static values = { url: String }

  connect() {
    this.colourScheme = window.matchMedia("(prefers-color-scheme: dark)")
    this.redraw = this.redraw.bind(this)
    this.colourScheme.addEventListener("change", this.redraw)

    fetch(this.urlValue)
      .then(res => res.json())
      .then(response => {
        this.chartData = response
        this.redraw()
      })
  }

  disconnect() {
    this.colourScheme?.removeEventListener("change", this.redraw)
    this.chart?.destroy()
  }

  redraw() {
    if (!this.chartData?.labels?.length) return

    this.chart?.destroy()
    this.chart = this.buildChart(this.chartData, this.tokens())
  }

  buildChart({ labels, series }, tokens) {
    const summaryEl = this.hasSummaryTarget ? this.summaryTarget : null

    return new Chart(this.canvasTarget, {
      type: "line",
      plugins: [verticalLinePlugin],
      data: {
        labels,
        datasets: series.map(s => ({
          label: s.label,
          data: s.values,
          borderColor: tokens.accent,
          borderWidth: 1.5,
          backgroundColor: this.shade(tokens.accent, tokens.paper, s.tone ?? 1),
          fill: true,
          tension: 0.3,
          pointRadius: 0,
          pointHoverRadius: 3
        }))
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        interaction: { mode: "index", intersect: false },
        font: { family: tokens.font },
        color: tokens.ink2,
        plugins: {
          verticalLine: { colour: tokens.ink2 },
          legend: {
            position: "top",
            align: "start",
            labels: { color: tokens.ink, font: { family: tokens.font }, boxWidth: 12, boxHeight: 12 }
          },
          tooltip: {
            enabled: false,
            external: summaryEl
              ? (ctx) => this.updateSummary(ctx, summaryEl)
              : undefined
          }
        },
        scales: {
          x: {
            stacked: true,
            grid: { display: false },
            border: { color: tokens.ink },
            ticks: { color: tokens.ink2, font: { family: tokens.font } }
          },
          y: {
            stacked: true,
            beginAtZero: true,
            grid: { color: tokens.ruleFaint },
            border: { display: false },
            ticks: { precision: 0, color: tokens.ink2, font: { family: tokens.font } }
          }
        }
      }
    })
  }

  // Mix the accent towards the paper colour. Chart.js paints fills over the
  // canvas, so an opaque mix keeps stacked tiers distinct where an alpha
  // fill would blend with the tier beneath.
  shade(colour, paper, tone) {
    const a = this.rgb(colour)
    const b = this.rgb(paper)
    const mix = (i) => Math.round(a[i] * tone + b[i] * (1 - tone))
    return `rgb(${mix(0)}, ${mix(1)}, ${mix(2)})`
  }

  rgb(colour) {
    const probe = document.createElement("span")
    probe.style.color = colour
    document.body.appendChild(probe)
    const value = getComputedStyle(probe).color
    probe.remove()
    return value.match(/\d+/g).slice(0, 3).map(Number)
  }

  tokens() {
    const style = getComputedStyle(document.documentElement)
    const token = (name, fallback) => style.getPropertyValue(name).trim() || fallback

    return {
      accent: token("--accent", "#2b4fb8"),
      ink: token("--ink", "#111111"),
      ink2: token("--ink-2", "#555555"),
      paper: token("--paper", "#f5f7fa"),
      ruleFaint: token("--rule-faint", "#c5ccd6"),
      font: token("--typeface-system", "system-ui, sans-serif")
    }
  }

  updateSummary({ tooltip }, el) {
    if (tooltip.opacity === 0 || !tooltip.dataPoints?.length) {
      el.textContent = " "
      return
    }
    const date = tooltip.title?.[0] ?? ""
    const parts = tooltip.dataPoints.map(dp => `${dp.dataset.label}: ${dp.formattedValue}`)
    el.textContent = `${date}  ·  ${parts.join("  ·  ")}`
  }
}
