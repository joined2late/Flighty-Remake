import type { Flight, Place } from "./types";
import { aircraftByReg, canSpendOnExtras, forecastKey, getKey, keptDelay, type Forecast } from "./api";
import { automaticBoard, loadBoard, recentDelay, savedBoard, type Delay } from "./board";
import { depTime, arrTime, fmtAgo, fmtDuration, fmtTime, type Tone } from "./flight";
import { inboundLate, alreadyTold } from "./monitor";
import { notify } from "./more";
import { airportFor, loadAirports } from "../data/airports";

const HOUR = 3_600_000, YEAR = 365.25 * 86_400_000;

/* ------------------------------------------------------------ Aircraft ages (1 unit per plane, looked up once) */

export interface AircraftInfo { reg: string; found: boolean; firstFlight?: number; delivery?: number; ageYears?: number; checkedAt: number }
const AGES = "window-seat:ages";
const readAges = (): Record<string, AircraftInfo> => { try { return JSON.parse(localStorage.getItem(AGES) ?? "{}"); } catch { return {}; } };

export const cleanReg = (r?: string) => { const x = (r ?? "").toUpperCase().replace(/\s/g, ""); return x.length >= 3 ? x : null; };
export const knownAircraft = (r?: string) => { const x = cleanReg(r); return x ? readAges()[x] ?? null : null; };
/** Looked up once; a plane the provider didn't know is tried again after 30 days. */
export const needsAge = (r?: string) => { const x = cleanReg(r); if (!x) return false; const k = readAges()[x]; return !k || (!k.found && Date.now() - k.checkedAt > 30 * 86_400_000); };

export function aircraftYears(i: AircraftInfo, now = Date.now()): number | null {
  const start = i.firstFlight ?? i.delivery;
  if (start) return Math.max(0, (now - start) / YEAR);
  return i.ageYears != null ? i.ageYears + (now - i.checkedAt) / YEAR : null;
}
export const ageText = (i: AircraftInfo | null) => { const y = i && aircraftYears(i); return y == null ? null : y < 1 ? "Under 1 year old" : `${y.toFixed(1)} years old`; };

const running = new Map<string, Promise<AircraftInfo | null>>();
export async function lookupAircraft(r?: string): Promise<AircraftInfo | null> {
  const x = cleanReg(r);
  if (!x) return null;
  if (!needsAge(x)) return readAges()[x];
  const p = running.get(x) ?? (async () => {
    const j = await aircraftByReg(x);
    const day = (s?: string) => (s && s.length >= 10 ? Date.parse(s.slice(0, 10) + "T00:00:00Z") || undefined : undefined);
    const info: AircraftInfo = j ? { reg: x, found: true, firstFlight: day(j.firstFlightDate), delivery: day(j.deliveryDate ?? j.rolloutDate), ageYears: j.ageYears ?? undefined, checkedAt: Date.now() }
      : { reg: x, found: false, checkedAt: Date.now() };
    localStorage.setItem(AGES, JSON.stringify({ ...readAges(), [x]: info }));
    return info;
  })();
  running.set(x, p);
  try { return await p; } finally { running.delete(x); }
}
/** Only while plenty is left for tracking flights. */
export async function automaticAge(r?: string): Promise<AircraftInfo | null> {
  if (!needsAge(r)) return knownAircraft(r);
  if (!getKey("aerodatabox") || !canSpendOnExtras(1)) return knownAircraft(r);
  return lookupAircraft(r).catch(() => knownAircraft(r));
}

/* ------------------------------------------------------------ Weather forecast at an hour (Open-Meteo, no key) */

export interface HourWeather { code: number; gust: number }
const wcache = new Map<string, { at: number; hours: Map<number, HourWeather> }>();
export async function weatherAtHour(p: Place, time: number): Promise<HourWeather | null> {
  const ahead = time - Date.now();
  if (ahead < -HOUR || ahead > 15 * 86_400_000) return null;
  const hour = Math.round(time / HOUR) * 3600;
  const c = wcache.get(p.iata);
  if (c && Date.now() - c.at < HOUR) return c.hours.get(hour) ?? null;
  try {
    const r = await fetch(`https://api.open-meteo.com/v1/forecast?latitude=${p.lat}&longitude=${p.lon}&hourly=weather_code,wind_gusts_10m&timeformat=unixtime&forecast_days=16`);
    const j = await r.json();
    const hours = new Map<number, HourWeather>();
    (j?.hourly?.time ?? []).forEach((t: number, i: number) => { const code = j.hourly.weather_code?.[i]; if (code != null) hours.set(t, { code, gust: j.hourly.wind_gusts_10m?.[i] ?? 0 }); });
    wcache.set(p.iata, { at: Date.now(), hours });
    return hours.get(hour) ?? null;
  } catch { return null; }
}

/** Weather known to slow airports down. */
export function weatherConcern(w: HourWeather): [string, Tone] | null {
  const c = w.code;
  if (c >= 95) return ["Thunderstorms", "red"];
  if (c === 75 || c === 86) return ["Heavy snow", "red"];
  if ([56, 57, 66, 67].includes(c)) return ["Freezing rain", "orange"];
  if ((c >= 71 && c <= 77) || c === 85) return ["Snow", "orange"];
  if (c === 45 || c === 48) return ["Fog", "orange"];
  if (c === 65 || c === 82) return ["Heavy rain", "orange"];
  if (w.gust >= 75) return [`Gusts to ${Math.round(w.gust)} km/h`, "red"];
  if (w.gust >= 50) return [`Gusts to ${Math.round(w.gust)} km/h`, "orange"];
  return null;
}

/* ------------------------------------------------------------ Delay outlook: real signals only */

export interface Factor { title: string; detail: string; source: string; tone: Tone }
export const outlookTone = (fs: Factor[]): Tone | null => (fs.some((x) => x.tone === "red") ? "red" : fs.some((x) => x.tone === "orange") ? "orange" : fs.length ? "green" : null);
export const outlookWord = (t: Tone | null) => (t === "red" ? "High" : t === "orange" ? "Medium" : t === "green" ? "Low" : "Not enough data");

const SOURCE: Record<string, string> = { aerodatabox: "AeroDataBox", airlabs: "AirLabs", aviationstack: "AviationStack" };

export function delayOutlook(f: Flight, depW: HourWeather | null, arrW: HourWeather | null, now = Date.now()): Factor[] {
  const list: Factor[] = [];
  const depDelay = Math.round((depTime(f) - f.depSched) / 60_000);
  if (depDelay >= 5) list.push({ title: "Already late", detail: `Expected to leave ${fmtDuration(depDelay * 60_000)} late.`, source: `${SOURCE[f.source] ?? "Latest update"}${f.updatedAt ? `, updated ${fmtAgo(now - f.updatedAt)}` : ""}`, tone: depDelay >= 30 ? "red" : "orange" });

  const i = f.inbound;
  if (i && i.reg === f.aircraftReg) {
    const src = `Inbound plane, AeroDataBox, checked ${fmtAgo(now - i.checkedAt)}`, late = inboundLate(f, now);
    if (late) list.push({ title: "Inbound plane late", detail: `${i.code} from ${i.from.city} is due ${fmtTime(i.arrTime, f.dep.tz)}. With a normal turnaround, about ${fmtDuration(late)} late.`, source: src, tone: late >= 30 * 60_000 ? "red" : "orange" });
    else if (i.cancelled) list.push({ title: "Inbound flight cancelled", detail: `${i.code} was cancelled, so another aircraft may be needed.`, source: src, tone: "orange" });
    else list.push({ title: i.landed ? "Inbound plane arrived" : "Inbound plane on time", detail: i.landed ? `${i.code} from ${i.from.city} has landed.` : `${i.code} from ${i.from.city} is due ${fmtTime(i.arrTime, f.dep.tz)}.`, source: src, tone: "green" });
  }

  const b = depTime(f) - now < 12 * HOUR ? savedBoard(f.dep.iata, 3) : null;
  const d: Delay | null = b && recentDelay(b, b.departures);
  if (b && d) list.push({ title: `${d.word} delays at ${f.dep.iata}`, detail: d.median >= 5 ? `Departures over the last two hours were typically ${fmtDuration(d.median * 60_000)} late; ${d.cancelled} of ${d.total} cancelled.` : "Departures over the last two hours were mostly on time.", source: `${f.dep.iata} departures board, AeroDataBox, ${fmtAgo(now - b.at)}`, tone: d.tone });

  const v = keptDelay<Forecast>(forecastKey(f), 72);
  if (v) {
    const late = v.buckets.slice(2).reduce((a, x) => a + x[1], 0);
    list.push({ title: "Recent history", detail: `${late}% of ${v.flights} flights in the last 90 days arrived 15 minutes or more late.`, source: "AeroDataBox delay statistics", tone: late >= 50 ? "red" : late >= 30 ? "orange" : "green" });
  }

  ([[depW, f.dep, depTime(f), "departure"], [arrW, f.arr, arrTime(f), "arrival"]] as [HourWeather | null, Place, number, string][]).forEach(([w, p, t, word]) => {
    if (!w) return;
    const c = weatherConcern(w);
    if (c) list.push({ title: `${c[0]} at ${p.iata}`, detail: `Forecast for around ${word}, ${fmtTime(t, p.tz)}.`, source: "Open-Meteo forecast", tone: c[1] });
    else if (word === "departure") list.push({ title: "No weather problems", detail: `Nothing that usually slows airports is forecast at ${f.dep.iata} or ${f.arr.iata}.`, source: "Open-Meteo forecast", tone: "green" });
  });
  return list;
}

/* ------------------------------------------------------------ Favourite airports: daily delay alerts (2 units each) */

export async function favouriteAlerts(codes: string[], on: boolean, now = Date.now()) {
  if (!on || !codes.length || !getKey("aerodatabox")) return;
  await loadAirports();
  for (const iata of codes) {
    const p = airportFor(iata);
    if (!p) continue;
    const key = `window-seat:favalert:${iata}`;
    if (now - Number(localStorage.getItem(key) ?? 0) < 23.5 * HOUR) continue;
    const hour = +new Intl.DateTimeFormat("en-GB", { hour: "numeric", hourCycle: "h23", timeZone: p.tz }).format(now);
    if (hour < 7 || hour > 21) continue;
    let board = savedBoard(iata, 1);
    if (!board) {
      if (!canSpendOnExtras(2)) continue;
      board = await loadBoard(p).catch(() => null) ?? await automaticBoard(p).catch(() => null);
    }
    localStorage.setItem(key, String(now));
    if (!board) continue;
    const sides = ([["departures", recentDelay(board, board.departures)], ["arrivals", recentDelay(board, board.arrivals)]] as [string, Delay | null][]).filter((x): x is [string, Delay] => !!x[1]);
    const rank = (t: string) => (t === "red" ? 2 : t === "orange" ? 1 : 0);
    const worst = sides.sort((a, b) => rank(b[1].tone) - rank(a[1].tone))[0];
    if (!worst || worst[1].tone === "green") continue;
    const day = new Intl.DateTimeFormat("en-CA", { timeZone: p.tz }).format(now);
    if (alreadyTold(`fav-${iata}-${day}-${worst[1].tone}`)) continue;
    const s = worst[1];
    notify(`${iata} · Delays at ${p.city}`, `${s.word} delays over the last two hours${s.median >= 5 ? `, ${worst[0]} typically ${fmtDuration(s.median * 60_000)} late` : ""}${s.cancelled ? `, ${s.cancelled} of ${s.total} cancelled` : ""}.`);
  }
}
