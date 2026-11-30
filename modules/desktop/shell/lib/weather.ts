// open-meteo, no key. Location from ~/.config/astal-shell/config.json ({"lat","lon"}); the last
// good reading is cached to disk so a dead network shows stale weather rather than nothing.
import GLib from "gi://GLib?version=2.0"
import { createPoll } from "./poll"
import { readFileAsync, writeFileAsync } from "ags/file"
import { fetch } from "ags/fetch"
import { toWeather, type Weather } from "./weather-core"

export { describe, glyph, type Hour, type Day, type Weather } from "./weather-core"

const cfgPath = `${GLib.get_user_config_dir()}/astal-shell/config.json`
const cachePath = `${GLib.get_user_cache_dir()}/astal-shell/weather.json`

async function readLocation(): Promise<{ lat: number; lon: number } | null> {
  try {
    const { lat, lon } = JSON.parse(await readFileAsync(cfgPath))
    return typeof lat === "number" && typeof lon === "number" ? { lat, lon } : null
  } catch {
    return null
  }
}

async function fetchWeather(): Promise<Weather> {
  const loc = await readLocation()
  if (!loc) return { ok: false, note: "set lat/lon in ~/.config/astal-shell/config.json" }
  try {
    const url =
      `https://api.open-meteo.com/v1/forecast?latitude=${loc.lat}&longitude=${loc.lon}` +
      `&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m` +
      `&hourly=temperature_2m,weather_code,precipitation_probability` +
      `&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset,uv_index_max,wind_speed_10m_max,precipitation_sum` +
      `&temperature_unit=fahrenheit&wind_speed_unit=mph&precipitation_unit=inch&timezone=auto&forecast_days=6`
    const res = await fetch(url)
    const w = toWeather(await res.json(), Date.now())
    writeFileAsync(cachePath, JSON.stringify(w)).catch(() => void 0)
    return w
  } catch (e) {
    console.warn("weather: fetch failed:", String(e))
    try {
      const cached: Weather = JSON.parse(await readFileAsync(cachePath))
      return { ...cached, note: "stale" }
    } catch {
      return { ok: false, note: String(e) }
    }
  }
}

// Ticks every minute but only fetches every 15 — or every minute while the last try failed,
// so one bad fetch at login does not mean 15 minutes of "stale".
const FRESH = 15 * 60_000
let last: Weather = { ok: false, note: "…" }
export const weather = createPoll<Weather>(last, 60_000, async () => {
  const due = !last.ok || last.note === "stale" || Date.now() - (last.at ?? 0) > FRESH
  if (!due) return last
  last = await fetchWeather()
  return last
})
