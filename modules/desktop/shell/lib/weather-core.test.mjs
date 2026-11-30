// node --test lib/weather-core.test.mjs (mise shell:test): open-meteo's answer as the shell's weather.
import { test } from "node:test"
import assert from "node:assert/strict"
import { toWeather, describe, glyph } from "./weather-core.ts"

test("a WMO code in words, at its boundaries", () => {
  const w = (c) => describe(c)
  assert.deepEqual([w(0), w(1), w(2), w(3), w(45), w(51), w(56), w(63), w(66), w(75), w(81), w(85), w(95)],
    ["clear", "mostly clear", "partly cloudy", "overcast", "fog", "drizzle", "icy drizzle", "rain", "icy rain", "snow", "showers", "snow showers", "storms"])
  assert.equal(w(undefined), "")
})

test("a glyph is the nearest code at or below, and a dot when there is no code", () => {
  assert.equal(glyph(2), glyph(1))
  assert.equal(glyph(50), glyph(48))
  assert.equal(glyph(99), glyph(95))
  assert.notEqual(glyph(0), glyph(3))
  assert.equal(glyph(undefined), "·")
})

// two days of hourly rows, 48 of them: the code of hour h is h, its temperature 100 + h
const p = (n) => String(n).padStart(2, "0")
const forecast = () => {
  // open-meteo's times are local, with no zone
  const time = Array.from({ length: 48 }, (_, h) => { const d = new Date(2026, 10, 29, h); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:00` })
  return {
    current: { temperature_2m: 50, apparent_temperature: 47, relative_humidity_2m: 60, weather_code: 3, wind_speed_10m: 8 },
    hourly: { time, temperature_2m: time.map((_, h) => 100 + h), weather_code: time.map((_, h) => h), precipitation_probability: time.map((_, h) => (h === 5 ? null : h)) },
    daily: {
      time: ["2026-11-29", "2026-11-30"], weather_code: [61, 0], temperature_2m_max: [55, 60], temperature_2m_min: [40, 41],
      precipitation_probability_max: [80, null], sunrise: ["a", "b"], sunset: ["c", "d"], uv_index_max: [2, null],
      wind_speed_10m_max: [12, 9], precipitation_sum: [0.4, 0],
    },
  }
}

test("the current reading, and today's high and low", () => {
  const w = toWeather(forecast(), 5)
  assert.deepEqual([w.ok, w.temp, w.feels, w.humidity, w.code, w.wind, w.high, w.low, w.at], [true, 50, 47, 60, 3, 8, 55, 40, 5])
})

test("the hours start an hour before now and run for 24, a missing chance of rain is 0", () => {
  const j = forecast()
  const w = toWeather(j, Date.parse("2026-11-29T10:30"))
  assert.equal(w.hours.length, 24)
  assert.deepEqual(w.hours[0], { t: Date.parse("2026-11-29T10:00"), temp: 110, code: 10, rain: 10 })
  assert.equal(toWeather(j, Date.parse("2026-11-29T10:00")).hours[0].code, 9)
  assert.equal(toWeather(j, 0).hours.find((h) => h.code === 5).rain, 0)
})

test("a day: local midnight, three-hourly skies from that day's rows, absent chances and UV are 0", () => {
  const w = toWeather(forecast(), 0)
  assert.equal(w.days[0].t, new Date(2026, 10, 29, 0, 0).getTime())
  assert.deepEqual(w.days[0].skies, [0, 3, 6, 9, 12, 15, 18, 21])
  assert.deepEqual(w.days[1].skies, [24, 27, 30, 33, 36, 39, 42, 45])
  assert.deepEqual([w.days[1].rain, w.days[1].uv, w.days[1].windMax, w.days[1].precip], [0, 0, 9, 0])
})
