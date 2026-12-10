import { fmtAgo } from "./flight";

export interface Weather { temp: number; code: number; day: boolean; at: number }

const WEATHER = "window-seat:weather";
const HOUR = 3_600_000;
/** Weather is kept for a day, so it can still be shown (with its age) without a connection. */
const savedWeather = (): Record<string, Weather> => {
  try { return JSON.parse(localStorage.getItem(WEATHER) ?? "{}"); } catch { return {}; }
};
export async function weatherAt(lat: number, lon: number): Promise<Weather | null> {
  const key = `${lat.toFixed(2)},${lon.toFixed(2)}`;
  const saved = savedWeather()[key];
  if (saved && Date.now() - saved.at < HOUR / 2) return saved;
  try {
    const r = await fetch(`https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&current=temperature_2m,weather_code,is_day`);
    const j = await r.json();
    const w = { temp: j.current.temperature_2m, code: j.current.weather_code, day: j.current.is_day === 1, at: Date.now() };
    const recent = Object.entries(savedWeather()).filter(([, x]) => Date.now() - x.at < 24 * HOUR).slice(-60);
    try { localStorage.setItem(WEATHER, JSON.stringify({ ...Object.fromEntries(recent), [key]: w })); } catch { /* storage full */ }
    return w;
  } catch {
    return saved && Date.now() - saved.at < 24 * HOUR ? saved : null;
  }
}
/** " • 3h ago" when the weather is more than an hour old. */
export const weatherAge = (w: Weather) => (Date.now() - w.at > HOUR ? ` • ${fmtAgo(Date.now() - w.at)}` : "");
export const weatherIcon = (w: Weather) => (w.code <= 1 ? (w.day ? "sun" : "moon") : w.code <= 2 ? "cloudSun" : w.code === 3 ? "cloud" : w.code <= 48 ? "fog" : w.code <= 67 ? "rain" : w.code <= 77 ? "snow" : w.code <= 82 ? "rain" : "storm");
export const weatherText = (c: number) => (c === 0 ? "clear" : c === 1 ? "mostly clear" : c === 2 ? "few clouds" : c === 3 ? "overcast" : c <= 48 ? "fog" : c <= 67 ? "rain" : c <= 77 ? "snow" : c <= 82 ? "showers" : "thunderstorms");
export const weatherColor = (w: Weather) => (w.code <= 2 ? "#ffb300" : w.code === 3 || w.code <= 48 ? "#8e8e93" : "#3d8bfd");

