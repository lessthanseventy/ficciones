// The pure half of lib/weather.ts: open-meteo's answer as the weather the shell draws, and the words and glyphs for a code.

export type Hour = { t: number; temp: number; code: number; rain: number }        // t = epoch ms
export type Day = {
  t: number; code: number; high: number; low: number; rain: number; sunrise: string; sunset: string; uv: number
  skies?: number[]   // weather codes at 00, 03 … 21 — the day at a glance on the board's wide rows
  windMax?: number   // mph
  precip?: number    // inches, the day's sum
}

export type Weather = {
  ok: boolean
  temp?: number      // °F
  feels?: number
  humidity?: number  // %
  code?: number      // WMO weather code
  wind?: number      // mph
  high?: number
  low?: number
  hours?: Hour[]     // the next 24, hourly
  days?: Day[]       // today + 5
  at?: number        // epoch ms of the reading
  note?: string      // why not ok
}

// nf-weather, never emoji: a colour-emoji glyph ignores the palette entirely (it renders as a
// bright orange tile with white ink, which is both off-theme and off-contrast). These take
// whatever colour the cell asks for, like every other glyph on the bar.
const glyphs: [number, string][] = [
  [0, "\ue30d"], [1, "\ue302"], [2, "\ue302"], [3, "\ue312"], [45, "\ue313"], [48, "\ue313"],
  [51, "\ue309"], [53, "\ue309"], [55, "\ue318"], [61, "\ue318"], [63, "\ue318"], [65, "\ue318"],
  [71, "\ue31a"], [73, "\ue31a"], [75, "\ue31a"], [80, "\ue309"], [81, "\ue318"], [82, "\ue31d"],
  [95, "\ue31d"], [96, "\ue31d"], [99, "\ue31d"],
]
/** A word or two for a WMO code: the forecast rows read, not just glyph. */
export function describe(code?: number): string {
  if (code === undefined) return ""
  if (code === 0) return "clear"
  if (code === 1) return "mostly clear"
  if (code === 2) return "partly cloudy"
  if (code === 3) return "overcast"
  if (code <= 48) return "fog"
  if (code <= 55) return "drizzle"
  if (code <= 57) return "icy drizzle"
  if (code <= 65) return "rain"
  if (code <= 67) return "icy rain"
  if (code <= 77) return "snow"
  if (code <= 82) return "showers"
  if (code <= 86) return "snow showers"
  return "storms"
}
export function glyph(code?: number): string {
  if (code === undefined) return "·"
  let g = "\ue312"
  for (const [c, s] of glyphs) if (code >= c) g = s
  return g
}

/** open-meteo's forecast JSON as the weather at `now`: the next 24 hours from an hour ago, and the days. */
// biome-ignore lint/suspicious/noExplicitAny: the response is read for the fields it is asked for
export function toWeather(j: any, now: number): Weather {
  const hours: Hour[] = j.hourly.time
    .map((t: string, i: number) => ({ t: Date.parse(t), temp: j.hourly.temperature_2m[i], code: j.hourly.weather_code[i], rain: j.hourly.precipitation_probability[i] ?? 0 }))
    .filter((h: Hour) => h.t >= now - 3600_000)
    .slice(0, 24)
  const days: Day[] = j.daily.time.map((t: string, i: number) => ({
    // a date alone is local midnight, as format.ts's localDay reads it (a core imports no sibling's values, so node can load it)
    t: Date.parse(`${t}T00:00`), code: j.daily.weather_code[i], high: j.daily.temperature_2m_max[i], low: j.daily.temperature_2m_min[i],
    rain: j.daily.precipitation_probability_max[i] ?? 0, sunrise: j.daily.sunrise[i], sunset: j.daily.sunset[i], uv: j.daily.uv_index_max[i] ?? 0,
    // hourly comes as 24 rows per day in the query's order, day i at i*24
    skies: Array.from({ length: 8 }, (_, k) => j.hourly.weather_code[i * 24 + k * 3]).filter((c: unknown) => typeof c === "number"),
    windMax: j.daily.wind_speed_10m_max?.[i], precip: j.daily.precipitation_sum?.[i],
  }))
  return {
    ok: true,
    temp: j.current.temperature_2m,
    feels: j.current.apparent_temperature,
    humidity: j.current.relative_humidity_2m,
    code: j.current.weather_code,
    wind: j.current.wind_speed_10m,
    high: days[0]?.high,
    low: days[0]?.low,
    hours,
    days,
    at: now,
  }
}
