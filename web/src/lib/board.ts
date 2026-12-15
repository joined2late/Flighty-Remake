import { airlineFor, parseFlightNumber } from "../data/airlines";
import { airportFor } from "../data/airports";
import { canSpendOnExtras, fetchBoard } from "./api";
import { distanceKm } from "./geo";
import type { Place } from "./types";

/** One flight on an airport's departures or arrivals board. Times are epoch milliseconds. */
export interface BoardFlight {
  id: string; airline: string; airlineName: string; code: string;
  /** The airport at the other end. */
  iata: string; city: string;
  sched: number;
  /** Expected or real time, when one was reported. */
  revised?: number;
  cancelled: boolean; done: boolean;
  terminal?: string; gate?: string; belt?: string;
}
export interface Board { iata: string; at: number; departures: BoardFlight[]; arrivals: BoardFlight[] }

/** All flights from five hours ago to seven hours ahead come from one lookup (2 units). */
export const BOARD_COST = 2, HOURS_BACK = 5, HOURS_AHEAD = 7;

export const boardTime = (f: BoardFlight) => f.revised ?? f.sched;
export const boardLate = (f: BoardFlight) => Math.round((boardTime(f) - f.sched) / 60_000);

const DONE = { dep: new Set(["departed", "enroute", "approaching", "arrived", "landed"]), arr: new Set(["arrived", "landed"]) };

export function boardRows(list: any, departing: boolean): BoardFlight[] {
  const seen = new Set<string>(), out: BoardFlight[] = [];
  for (const x of Array.isArray(list) ? list : []) {
    const here = x[departing ? "departure" : "arrival"] ?? x.movement, there = x[departing ? "arrival" : "departure"] ?? x.movement;
    const ms = (t: any) => { const v = t?.utc ? Date.parse(String(t.utc).replace(" ", "T")) : NaN; return Number.isNaN(v) ? undefined : v; };
    const sched = ms(here?.scheduledTime);
    if (sched === undefined) continue;
    const p = parseFlightNumber(String(x.number ?? "")), code = p ? `${p.airline} ${p.number}` : String(x.number ?? "");
    const id = `${code}-${sched}`;
    if (seen.has(id)) continue;
    seen.add(id);
    const airline = p?.airline ?? x.airline?.iata ?? "??", status = String(x.status ?? "").toLowerCase(), iata = there?.airport?.iata ?? "";
    out.push({
      id, airline, airlineName: x.airline?.name ?? airlineFor(airline).name, code, iata, city: airportFor(iata)?.city ?? there?.airport?.municipalityName ?? there?.airport?.name ?? "Unknown",
      sched, revised: ms(here.revisedTime) ?? ms(here.runwayTime), cancelled: status.startsWith("cancel"), done: DONE[departing ? "dep" : "arr"].has(status),
      terminal: here.terminal || undefined, gate: here.gate || undefined, belt: here.baggageBelt || undefined,
    });
  }
  return out.sort((a, b) => a.sched - b.sched);
}

const KEY = "window-seat:boards";
const all = (): Record<string, Board> => { try { return JSON.parse(localStorage.getItem(KEY) ?? "{}"); } catch { return {}; } };

/** The last board loaded for this airport, if it is from the last 12 hours. */
export function savedBoard(iata: string, hours = 12): Board | null {
  const b = all()[iata];
  return b && Date.now() - b.at < hours * 3_600_000 ? b : null;
}

const loading = new Map<string, Promise<Board | null>>();
/** The listing without asking the user: what is saved from the last three hours, else a new one while there is plenty
 *  left for tracking flights, else the older one. Two cards asking at once share one lookup. */
export async function automaticBoard(p: Place): Promise<Board | null> {
  const hit = savedBoard(p.iata, 3);
  if (hit) return hit;
  if (!canSpendOnExtras(BOARD_COST)) return savedBoard(p.iata);
  const job = loading.get(p.iata) ?? loadBoard(p);
  loading.set(p.iata, job);
  try { return (await job) ?? savedBoard(p.iata); } catch { return savedBoard(p.iata); } finally { loading.delete(p.iata); }
}

export interface Delay { total: number; cancelled: number; median: number; tone: "green" | "orange" | "red"; word: string }
/** The two hours before the listing was loaded. Null with fewer than three flights to judge by. */
export function recentDelay(b: Board, list: BoardFlight[]): Delay | null {
  const some = list.filter((f) => (f.cancelled || f.revised !== undefined) && f.sched <= b.at && f.sched > b.at - 2 * 3_600_000);
  if (some.length < 3) return null;
  const late = some.filter((f) => !f.cancelled).map((f) => Math.max(0, boardLate(f))).sort((x, y) => x - y);
  const cancelled = some.filter((f) => f.cancelled).length, median = late[Math.floor(late.length / 2)] ?? 0, gone = cancelled / some.length;
  const tone = median >= 45 || gone >= 0.2 ? "red" : median >= 15 || gone >= 0.08 ? "orange" : "green";
  return { total: some.length, cancelled, median, tone, word: tone === "red" ? "Major" : tone === "orange" ? "Some" : "Normal" };
}

export async function loadBoard(p: Place): Promise<Board | null> {
  const now = Date.now();
  const local = (ms: number) => new Intl.DateTimeFormat("sv-SE", { timeZone: p.tz, year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit" }).format(ms).replace(" ", "T");
  const json = await fetchBoard(p.iata, local(now - HOURS_BACK * 3_600_000), local(now + HOURS_AHEAD * 3_600_000 - 60_000));
  const board: Board = { iata: p.iata, at: now, departures: boardRows(json?.departures, true), arrivals: boardRows(json?.arrivals, false) };
  if (!board.departures.length && !board.arrivals.length) return null;
  // A busy airport is about 200 KB, so only the last five are kept.
  const keep = Object.entries(all()).filter(([k, b]) => k !== p.iata && now - b.at < 12 * 3_600_000).sort((a, b) => b[1].at - a[1].at).slice(0, 4);
  try { localStorage.setItem(KEY, JSON.stringify(Object.fromEntries([...keep, [p.iata, board]]))); } catch { try { localStorage.removeItem(KEY); } catch { /* storage is off */ } }
  return board;
}

export interface Score { onTime: number; late: number; cancelled: number; total: number }
/** Punctuality of the flights due so far. Flights nobody has reported on are left out. */
export function score(b: Board, list: BoardFlight[]): Score {
  const s = { onTime: 0, late: 0, cancelled: 0, total: 0 };
  for (const f of list) {
    if (f.cancelled) s.cancelled++;
    else if (f.revised === undefined || f.sched > b.at) continue;
    else if (boardLate(f) >= 15) s.late++;
    else s.onTime++;
    s.total++;
  }
  return s;
}

/* ------------------------------------------------------------------ Gates (OpenStreetMap through Overpass: free, no key, kept a month) */

export interface Gate { name: string; lat: number; lon: number }
const GATES = "window-seat:gates";
const asked = new Map<string, number>();
let builtIn: Promise<Record<string, [string, number, number][]>> | undefined;
export async function gatesAt(p: Place): Promise<Gate[]> {
  // The major airports come with the website, so they work without a connection.
  builtIn ??= fetch(`${import.meta.env.BASE_URL}gates.json`).then((r) => (r.ok ? r.json() : {})).catch(() => { builtIn = undefined; return {}; });
  const known = (await builtIn)?.[p.iata];
  if (known?.length) return known.map(([name, lat, lon]) => ({ name, lat, lon }));
  let kept: Record<string, { at: number; gates: Gate[] }> = {};
  try { kept = JSON.parse(localStorage.getItem(GATES) ?? "{}"); } catch { /* storage is off */ }
  const old = kept[p.iata];
  if (old && Date.now() - old.at < 30 * 86_400_000) return old.gates;
  // The service is shared and free, so a failed lookup waits a few minutes before the next try.
  if (Date.now() - (asked.get(p.iata) ?? 0) < 300_000) return old?.gates ?? [];
  asked.set(p.iata, Date.now());
  try {
    const q = `[out:json][timeout:20];nwr[aeroway=gate][ref](around:6000,${p.lat},${p.lon});out center tags 600;`;
    const r = await fetch(`https://overpass-api.de/api/interpreter?data=${encodeURIComponent(q)}`);
    if (!r.ok) return old?.gates ?? [];
    const seen = new Set<string>(), gates: Gate[] = [];
    for (const e of (await r.json()).elements ?? []) {
      const at = e.center ?? e, name = e.tags?.ref;
      if (!name || name.length > 6 || seen.has(name) || !Number.isFinite(at.lat)) continue;
      seen.add(name);
      gates.push({ name, lat: at.lat, lon: at.lon });
    }
    try { localStorage.setItem(GATES, JSON.stringify({ ...kept, [p.iata]: { at: Date.now(), gates } })); } catch { /* storage is off */ }
    return gates;
  } catch { return old?.gates ?? []; }
}

/** The airport of a flight the map is zoomed in on, if any. */
export const nearAirport = (places: Place[], at: { lat: number; lon: number }, zoom: number): Place | undefined =>
  zoom < 12.5 ? undefined : places.find((p) => distanceKm(p, at) < 8);
