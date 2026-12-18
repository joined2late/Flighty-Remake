import type { Flight, FlightSource, FlightStatus, LivePosition, Place } from "./types";
import { airlineFor, parseFlightNumber } from "../data/airlines";
import { airportFor, loadAirports, type Airport } from "../data/airports";
import { localDate, zonedToUtc } from "./demo";
import { distanceKm } from "./geo";
import { arrTime, depTime, phase } from "./flight";
import { changes } from "./more";

// Real flight data, called straight from the browser with the user's own free keys.
// Keys are typed into Settings, kept in this browser's localStorage, and only ever sent to the provider they
// belong to. They are never in the code or the repo.
//
//   AeroDataBox (RapidAPI, or API.Market as a backup): any date, gates, delays, aircraft, routes.
//   AirLabs and AviationStack:                         current flights only.
//   adsb.lol standing data:                            no key; the real route of a flight number, without times.

export type LiveSource = "aerodatabox" | "airlabs" | "aviationstack";
/** Where a key is kept, in the order they are used: the main one, then three backups. */
export type Space = "aerodatabox" | "aerodatabox.market" | "airlabs" | "aviationstack";

export const SPACES: Record<Space, { place: string; name: string; source: LiveSource; limit: number; monthly: boolean; signup: string; detail: string }> = {
  aerodatabox: {
    place: "Main", name: "AeroDataBox (RapidAPI)", source: "aerodatabox", limit: 400, monthly: true, signup: "https://rapidapi.com/aedbx-aedbx/api/aerodatabox",
    detail: "Everything, on any date. When it runs out, the next key below is used.",
  },
  "aerodatabox.market": {
    place: "Backup 1", name: "AeroDataBox (API.Market)", source: "aerodatabox", limit: 400, monthly: false, signup: "https://api.market/store/aedbx/aerodatabox",
    detail: "The same data as the main one, with its own free key. Its free plan may be a single amount that doesn't start again, so it is counted that way.",
  },
  airlabs: {
    place: "Backup 2", name: "AirLabs", source: "airlabs", limit: 1000, monthly: true, signup: "https://airlabs.co/signup",
    detail: "Current flights only. Its free plan has times and status; gates are often missing.",
  },
  aviationstack: {
    place: "Backup 3", name: "AviationStack", source: "aviationstack", limit: 100, monthly: true, signup: "https://aviationstack.com/signup/free",
    detail: "Current flights only, with gates and delays.",
  },
};
const ALL = Object.keys(SPACES) as Space[];
export const SOURCES: Record<LiveSource, { name: string }> = { aerodatabox: { name: "AeroDataBox" }, airlabs: { name: "AirLabs" }, aviationstack: { name: "AviationStack" } };

export class ApiError extends Error {}
/** This key is used up, rejected or its provider is down: the next one may still answer. */
export class SwitchError extends ApiError {}
/** The provider couldn't be reached, so nothing was charged. */
export class OfflineError extends ApiError {}
/** No key is saved yet, so real times can't be looked up. */
export class NoKeyError extends ApiError {
  constructor() { super("Add a free flight data key to look up real flights."); }
}

/* ------------------------------------------------------------------ Keys and monthly budget */

const KEYS = "window-seat:keys";
const QUOTA = "window-seat:quota";

const read = <T,>(k: string, fallback: T): T => {
  try { return (JSON.parse(localStorage.getItem(k) ?? "null") as T) ?? fallback; } catch { return fallback; }
};

export const keyIn = (s: Space): string => read<Partial<Record<Space, string>>>(KEYS, {})[s] ?? "";
export function setKey(s: Space, key: string) {
  localStorage.setItem(KEYS, JSON.stringify({ ...read(KEYS, {}), [s]: key.trim() || undefined }));
}
const spacesOf = (s: LiveSource) => ALL.filter((x) => SPACES[x].source === s && keyIn(x));
/** The first key for a provider, or "" without one. */
export const getKey = (s: LiveSource): string => keyIn(spacesOf(s)[0] ?? "aerodatabox") && spacesOf(s).length ? keyIn(spacesOf(s)[0]) : "";
export const hasAnyKey = () => ALL.some((s) => !!keyIn(s));

const month = () => new Date().toISOString().slice(0, 7);
type Usage = { month: string; total?: Partial<Record<Space, number>> } & { [k: string]: any };
const usage = (): Usage => {
  const q = read<Usage>(QUOTA, { month: month() });
  return q.month === month() ? q : { month: month(), total: q.total };
};
/** The estimate: what this browser has asked for. Set to the full amount when a provider says it is used up. */
export const used = (s: Space): number => (SPACES[s].monthly ? usage()[s] : usage().total?.[s]) ?? 0;
export function setUsed(s: Space, n: number) {
  const q = usage(), v = Math.max(0, n);
  localStorage.setItem(QUOTA, JSON.stringify(SPACES[s].monthly ? { ...q, [s]: v } : { ...q, total: { ...q.total, [s]: v } }));
}
const left = (s: Space) => Math.max(0, SPACES[s].limit - used(s));
const costOf = (s: LiveSource) => (s === "aerodatabox" ? 2 : 1);

/** Automatic refreshes keep a reserve for searches the user makes. */
function canSpend(s: LiveSource, cost: number, manual: boolean) {
  const list = spacesOf(s);
  return list.some((x) => left(x) >= cost) && list.reduce((a, x) => a + left(x), 0) >= cost + (manual ? 0 : s === "aviationstack" ? 5 : 20);
}
/** Airport figures and forecasts load by themselves only while this much is left for tracking flights. */
export const canSpendOnExtras = (cost: number) => spacesOf("aerodatabox").some((x) => left(x) >= cost) && spacesOf("aerodatabox").reduce((a, x) => a + left(x), 0) >= cost + 100;
function checkBudget(s: LiveSource, cost: number, manual: boolean) {
  if (!canSpend(s, cost, manual)) throw new SwitchError(`${SOURCES[s].name} free limit reached. Add a backup key in Settings to carry on now.`);
}
const ORDER: LiveSource[] = ["aerodatabox", "airlabs", "aviationstack"];
/** The provider the next automatic refresh will use: the first with a key and something left. */
export const currentSource = (): LiveSource | undefined => ORDER.find((s) => canSpend(s, costOf(s), false));
export type SpaceState = "in use" | "ready" | "used up" | "empty";
export function spaceState(s: Space): SpaceState {
  if (!keyIn(s)) return "empty";
  if (left(s) < costOf(SPACES[s].source)) return "used up";
  return ALL.find((x) => keyIn(x) && left(x) >= costOf(SPACES[x].source)) === s ? "in use" : "ready";
}

/* ------------------------------------------------------------------ Shared mapping */

const parseUtc = (s?: string | null): number | undefined => {
  if (!s) return undefined;
  const ms = Date.parse(s.replace(" ", "T").replace(/(Z|[+-]\d{2}:?\d{2})?$/, (z) => z || "Z"));
  return Number.isNaN(ms) ? undefined : ms;
};

const flightId = (airline: string, number: string, dep: Place, depSched: number) => `${airline}${number}-${localDate(depSched, dep.tz)}-${dep.iata}`;

const toPlace = (a: Airport): Place => ({ iata: a.iata, name: a.name, city: a.city, lat: a.lat, lon: a.lon, tz: a.tz });

/* ------------------------------------------------------------------ AeroDataBox */

const ADB_HOST = "aerodatabox.p.rapidapi.com";
const ADB_STATUS: Record<string, FlightStatus> = {
  expected: "scheduled", delayed: "scheduled", checkin: "checkin", boarding: "boarding", gateclosed: "gateclosed",
  departed: "departed", enroute: "enroute", approaching: "approaching", arrived: "arrived", landed: "landed",
  canceled: "cancelled", canceleduncertain: "cancelled", diverted: "diverted",
};

// The free plan allows one request a second, so calls wait their turn.
let queue: Promise<unknown> = Promise.resolve();
function inTurn<T>(run: () => Promise<T>): Promise<T> {
  const result = queue.then(run, run);
  queue = result.catch(() => {}).then(() => new Promise((r) => setTimeout(r, 1100)));
  return result;
}

const MARKET = "https://prod.api.market/api/v1/aedbx/aerodatabox";

/** Sends one request with the first key that still has enough left. One that is used up or rejected hands over to the next. */
async function adb(path: string, manual: boolean, cost = 2): Promise<any | null> {
  return inTurn(async () => {
    checkBudget("aerodatabox", cost, manual);
    let last: Error | undefined;
    for (const space of spacesOf("aerodatabox").filter((x) => left(x) >= cost)) {
      try { return await adbWith(space, path, cost); } catch (e) {
        if (!(e instanceof SwitchError)) throw e;
        last = e;
      }
    }
    throw last ?? new SwitchError("AeroDataBox free limit reached.");
  });
}

async function adbWith(space: Space, path: string, cost: number): Promise<any | null> {
  const key = keyIn(space);
  let r: Response;
  try {
    r = space === "aerodatabox.market"
      ? await fetch(MARKET + path, { headers: { "x-api-market-key": key } })
      : await fetch(`https://${ADB_HOST}${path}`, { headers: { "X-RapidAPI-Key": key, "X-RapidAPI-Host": ADB_HOST } });
  } catch {
    throw new OfflineError("Couldn't reach AeroDataBox. Check your connection.");
  }
  const full = () => { setUsed(space, SPACES[space].limit); return new SwitchError(`${SPACES[space].name} free limit reached.`); };
  if (r.status === 401 || r.status === 403) {
    // RapidAPI gives the same answer for a wrong key and for a key without the free plan.
    const why = String(await r.json().then((j) => j?.message ?? "").catch(() => ""));
    throw new SwitchError(`${SPACES[space].name} rejected the key${why ? ` (${why})` : ""}. Check it in Settings, and that your account is subscribed to the free Basic plan.`);
  }
  if (r.status === 402) throw full();
  if (r.status === 429) {
    // The same code means "too fast" and "used up"; only the text tells them apart.
    const why = await r.text().catch(() => "");
    if (!/per second/i.test(why) && /month|quota|units/i.test(why)) throw full();
    throw new ApiError("AeroDataBox is limiting requests. Try again in a minute.");
  }
  if (r.status === 400) { const m = await r.json().then((j) => j?.message).catch(() => ""); throw new ApiError(m ? `AeroDataBox: ${m}` : "AeroDataBox has no flights for this date."); }
  setUsed(space, used(space) + cost);
  if (r.status === 204 || r.status === 404) return null;
  if (!r.ok) throw new SwitchError(`AeroDataBox lookup failed (HTTP ${r.status}).`);
  return r.json();
}

function adbPlace(side: any, fallback?: Place): Place {
  const a = side?.airport;
  if (!a?.iata && !a?.icao && fallback) return fallback;
  const known = a?.iata ? airportFor(a.iata) : undefined;
  return {
    iata: a?.iata ?? a?.icao ?? "???",
    name: a?.shortName ?? a?.name ?? known?.name ?? "",
    city: a?.municipalityName ?? known?.city ?? a?.name ?? "",
    lat: a?.location?.lat ?? known?.lat ?? 0,
    lon: a?.location?.lon ?? known?.lon ?? 0,
    tz: a?.timeZone ?? known?.tz ?? "UTC",
  };
}

/** One AeroDataBox flight. `from` fills in the departure airport that airport listings leave out. */
export function fromAeroDataBox(raw: any, airline: string, number: string, from?: Place): Flight | null {
  const dep = adbPlace(raw.departure, from), arr = adbPlace(raw.arrival);
  const at = (t: any) => parseUtc(t?.utc);
  const depSched = at(raw.departure?.scheduledTime);
  if (depSched === undefined || arr.iata === "???") return null;
  const km = distanceKm(dep, arr);
  const arrSched = at(raw.arrival?.scheduledTime) ?? depSched + (km / 830) * 3_600_000 + 35 * 60_000;
  const status = ADB_STATUS[String(raw.status ?? "").toLowerCase()] ?? "unknown";
  const landed = status === "landed" || status === "arrived";
  const departed = landed || status === "departed" || status === "enroute" || status === "approaching";
  // Only a real update from the airline or airport moves the times. AeroDataBox's own forecast (predictedTime)
  // only shows in the Detailed Timetable, or a flight a week away would look late.
  const depRev = at(raw.departure?.revisedTime);
  const arrRev = at(raw.arrival?.revisedTime);
  const loc = raw.location;
  const live: LivePosition | undefined = loc?.lat != null && loc?.lon != null
    ? { lat: loc.lat, lon: loc.lon, altitudeFt: loc.altitude?.feet, speedKt: loc.groundSpeed?.kt, track: loc.trueTrack?.deg, at: parseUtc(loc.reportedAtUtc) ?? Date.now(), source: "aerodatabox" }
    : undefined;
  return {
    id: flightId(airline, number, dep, depSched), airline, number, dep, arr,
    depSched, depEst: depRev, depActual: departed ? depRev ?? at(raw.departure?.runwayTime) : undefined,
    arrSched, arrEst: arrRev, arrActual: landed ? arrRev ?? at(raw.arrival?.runwayTime) : undefined,
    depTerminal: raw.departure?.terminal, depGate: raw.departure?.gate,
    arrTerminal: raw.arrival?.terminal, arrGate: raw.arrival?.gate, baggage: raw.arrival?.baggageBelt,
    aircraftModel: raw.aircraft?.model, aircraftReg: raw.aircraft?.reg, icao24: raw.aircraft?.modeS?.toLowerCase(),
    apiStatus: status, live, distanceKm: Math.round(km),
    takeOff: departed ? at(raw.departure?.runwayTime) : undefined, landing: landed ? at(raw.arrival?.runwayTime) : undefined,
    depPredicted: at(raw.departure?.predictedTime), arrPredicted: at(raw.arrival?.predictedTime), source: "aerodatabox", updatedAt: Date.now(),
  };
}

/** Airline and number from the response ("QF 1"), for listings that mix airlines. */
function listed(raw: any, from?: Place): Flight | null {
  const p = parseFlightNumber(String(raw.number ?? ""));
  return p ? fromAeroDataBox(raw, p.airline, p.number, from) : null;
}

const asList = (x: any): any[] => (Array.isArray(x) ? x : x ? [x] : []);
const isFlight = (f: Flight | null): f is Flight => f !== null;

/* ------------------------------------------------------------------ AviationStack */

const AVS_STATUS: Record<string, FlightStatus> = {
  scheduled: "scheduled", active: "enroute", landed: "landed", cancelled: "cancelled", diverted: "diverted", incident: "diverted",
};

async function avs(airline: string, number: string, manual: boolean): Promise<Flight[]> {
  checkBudget("aviationstack", 1, manual);
  let json: any;
  let status = 0;
  try {
    const q = new URLSearchParams({ access_key: getKey("aviationstack"), flight_iata: airline + number, limit: "10" });
    const r = await fetch(`https://api.aviationstack.com/v1/flights?${q}`);
    status = r.status;
    json = await r.json();
  } catch {
    throw new OfflineError("Couldn't reach AviationStack. Check your connection.");
  }
  const code = json?.error?.code as string | undefined;
  if (code === "invalid_access_key" || code === "missing_access_key" || code === "inactive_user") throw new SwitchError("AviationStack rejected the key. Check it in Settings.");
  if (code === "usage_limit_reached") { setUsed("aviationstack", SPACES.aviationstack.limit); throw new SwitchError("AviationStack free limit reached for this month."); }
  if (code === "rate_limit_reached" || status === 429) throw new ApiError("AviationStack is rate limiting requests. Try again in a minute.");
  if (code === "https_access_restricted") throw new ApiError("This AviationStack key doesn't allow secure requests, which browsers require. It still works in the iPhone app; use an AeroDataBox key here.");
  if (json?.error) throw new ApiError(json.error.message ?? "AviationStack lookup failed.");
  if (!Array.isArray(json?.data)) throw new ApiError(`AviationStack lookup failed (HTTP ${status}).`);
  setUsed("aviationstack", used("aviationstack") + 1);
  await loadAirports();
  return (json.data as any[]).map((x) => fromAviationStack(x, airline, number)).filter(isFlight);
}

export function fromAviationStack(raw: any, airline: string, number: string): Flight | null {
  const side = (s: any): Place => {
    const known = airportFor(s?.iata ?? "");
    return { iata: s?.iata ?? "???", name: known?.name ?? s?.airport ?? "", city: known?.city ?? s?.airport ?? "", lat: known?.lat ?? 0, lon: known?.lon ?? 0, tz: s?.timezone ?? known?.tz ?? "UTC" };
  };
  const dep = side(raw.departure), arr = side(raw.arrival);
  // Times are labelled "+00:00" but are the local wall clock at the airport.
  const at = (s: string | null | undefined, tz: string) => (s && s.length >= 16 ? zonedToUtc(s.slice(0, 10), s.slice(11, 16), tz) : undefined);
  const depSched = at(raw.departure?.scheduled, dep.tz), arrSched = at(raw.arrival?.scheduled, arr.tz);
  if (depSched === undefined || arrSched === undefined) return null;
  // "estimated" is often just the schedule; the reported delay is more reliable.
  const est = (e: number | undefined, sched: number, delay: number | null | undefined) => {
    const d = delay != null ? sched + delay * 60_000 : undefined;
    return e !== undefined && d !== undefined ? Math.max(e, d) : e ?? d;
  };
  const l = raw.live;
  return {
    id: flightId(airline, number, dep, depSched), airline, number, dep, arr,
    depSched, depEst: est(at(raw.departure.estimated, dep.tz), depSched, raw.departure.delay), depActual: at(raw.departure.actual ?? raw.departure.actual_runway, dep.tz),
    arrSched, arrEst: est(at(raw.arrival.estimated ?? raw.arrival.estimated_runway, arr.tz), arrSched, raw.arrival.delay), arrActual: at(raw.arrival.actual ?? raw.arrival.actual_runway, arr.tz),
    depTerminal: raw.departure.terminal ?? undefined, depGate: raw.departure.gate ?? undefined,
    arrTerminal: raw.arrival.terminal ?? undefined, arrGate: raw.arrival.gate ?? undefined, baggage: raw.arrival.baggage ?? undefined,
    aircraftModel: raw.aircraft?.iata ?? undefined, aircraftReg: raw.aircraft?.registration ?? undefined, icao24: raw.aircraft?.icao24?.toLowerCase(),
    apiStatus: AVS_STATUS[raw.flight_status] ?? "unknown",
    live: l?.latitude != null && l?.longitude != null && !l.is_ground
      ? { lat: l.latitude, lon: l.longitude, altitudeFt: l.altitude != null ? Math.round(l.altitude * 3.28084) : undefined, speedKt: l.speed_horizontal != null ? Math.round(l.speed_horizontal * 0.539957) : undefined, track: l.direction ?? undefined, at: parseUtc(l.updated) ?? Date.now(), source: "aviationstack" }
      : undefined,
    distanceKm: Math.round(distanceKm(dep, arr)), source: "aviationstack", updatedAt: Date.now(),
  };
}

/* ------------------------------------------------------------------ AirLabs */

async function airlabs(airline: string, number: string, manual: boolean): Promise<Flight[]> {
  checkBudget("airlabs", 1, manual);
  let json: any;
  try {
    json = await (await fetch(`https://airlabs.co/api/v9/flight?${new URLSearchParams({ flight_iata: airline + number, api_key: keyIn("airlabs") })}`)).json();
  } catch {
    throw new OfflineError("Couldn't reach AirLabs. Check your connection.");
  }
  if (json?.error) {
    const code = String(json.error.code ?? "").toLowerCase();
    if (code.includes("api_key")) throw new SwitchError("AirLabs rejected the key. Check it in Settings.");
    if (/minute|hour/.test(code)) throw new SwitchError("AirLabs is limiting requests. Try again later.");
    if (code.includes("limit")) { setUsed("airlabs", SPACES.airlabs.limit); throw new SwitchError("AirLabs free limit reached for this month."); }
    setUsed("airlabs", used("airlabs") + 1);
    if (/no_data|not_found/.test(code)) return [];
    throw new SwitchError(`AirLabs: ${json.error.message ?? "lookup failed"}.`);
  }
  setUsed("airlabs", used("airlabs") + 1);
  await loadAirports();
  const f = json?.response ? fromAirLabs(json.response, airline, number) : null;
  return f ? [f] : [];
}

export function fromAirLabs(x: any, airline: string, number: string): Flight | null {
  const d = airportFor(x.dep_iata ?? ""), a = airportFor(x.arr_iata ?? "");
  if (!d || !a) return null;
  const dep = toPlace(d), arr = toPlace(a);
  // Times come as a Unix time, or as local airport time.
  const at = (k: string, tz: string): number | undefined => (x[`${k}_ts`] > 0 ? x[`${k}_ts`] * 1000 : typeof x[k] === "string" && x[k].length >= 16 ? zonedToUtc(x[k].slice(0, 10), x[k].slice(11, 16), tz) : undefined);
  const depSched = at("dep_time", dep.tz);
  if (depSched === undefined) return null;
  const arrSched = at("arr_time", arr.tz) ?? (x.duration ? depSched + x.duration * 60_000 : undefined);
  if (arrSched === undefined) return null;
  const s = (v: any) => (v == null || v === "" ? undefined : String(v));
  const status = ({ scheduled: "scheduled", "en-route": "enroute", active: "enroute", landed: "landed", cancelled: "cancelled" } as Record<string, FlightStatus>)[x.status] ?? "unknown";
  return {
    id: flightId(airline, number, dep, depSched), airline, number, dep, arr,
    depSched, depEst: at("dep_estimated", dep.tz) ?? (x.dep_delayed != null ? depSched + x.dep_delayed * 60_000 : undefined), depActual: at("dep_actual", dep.tz),
    arrSched, arrEst: at("arr_estimated", arr.tz) ?? (x.arr_delayed != null ? arrSched + x.arr_delayed * 60_000 : undefined), arrActual: at("arr_actual", arr.tz),
    depTerminal: s(x.dep_terminal), depGate: s(x.dep_gate), arrTerminal: s(x.arr_terminal), arrGate: s(x.arr_gate), baggage: s(x.arr_baggage),
    aircraftModel: s(x.model) ?? s(x.aircraft_icao), aircraftReg: s(x.reg_number), icao24: s(x.hex)?.toLowerCase(), apiStatus: status,
    live: status === "enroute" && x.lat != null && x.lng != null
      ? { lat: +x.lat, lon: +x.lng, altitudeFt: x.alt != null ? Math.round(x.alt * 3.28084) : undefined, speedKt: x.speed != null ? Math.round(x.speed * 0.539957) : undefined, track: x.dir ?? undefined, at: x.updated ? x.updated * 1000 : Date.now(), source: "airlabs" }
      : undefined,
    distanceKm: Math.round(distanceKm(dep, arr)), source: "airlabs", updatedAt: Date.now(),
  };
}

/* ------------------------------------------------------------------ What the app calls */

/** Asks each provider in turn until one answers. Moves on when one is used up, rejects its key or is down. */
async function lookup(airline: string, number: string, date: string, manual: boolean): Promise<Flight[]> {
  if (!hasAnyKey()) throw new NoKeyError();
  let first: Error | undefined, wrongDay = false;
  for (const s of ORDER.filter((x) => getKey(x))) {
    try {
      if (s === "aerodatabox") {
        const json = await adb(`/flights/number/${airline}${number}/${date}?withAircraftImage=false&withLocation=true&dateLocalRole=Departure`, manual);
        return asList(json).map((x) => fromAeroDataBox(x, airline, number)).filter(isFlight);
      }
      const all = await (s === "airlabs" ? airlabs : avs)(airline, number, manual);
      const found = all.filter((f) => localDate(f.depSched, f.dep.tz) === date);
      if (found.length) return found;
      wrongDay ||= all.length > 0;
    } catch (e) {
      if (!(e instanceof SwitchError)) throw e;
      first ??= e;
    }
  }
  if (wrongDay) throw new ApiError("AirLabs and AviationStack only cover current flights. Other dates need AeroDataBox.");
  if (first) throw first;
  return [];
}

/** Every leg of a flight number departing on a local date (YYYY-MM-DD). */
export const searchFlights = (airline: string, number: string, date: string): Promise<Flight[]> => lookup(airline, number, date, true);

const listings = new Map<string, Flight[]>();

/** Every departure from one airport to another on a local date. Costs 4 units (two half-day listings), once per airport and day. */
export async function searchRoute(from: Airport, to: Airport, date: string): Promise<Flight[]> {
  if (!getKey("aerodatabox")) {
    if (!hasAnyKey()) throw new NoKeyError();
    throw new ApiError("Finding flights by route needs an AeroDataBox key. Search by flight number instead.");
  }
  const key = `${from.iata}-${date}`;
  if (!listings.has(key)) {
    const all: Flight[] = [];
    for (const [a, b] of [["00:00", "11:59"], ["12:00", "23:59"]]) {
      const json = await adb(`/flights/airports/iata/${from.iata}/${date}T${a}/${date}T${b}?direction=Departure&withLeg=true&withCancelled=true&withCodeshared=false&withCargo=false&withPrivate=false`, true);
      asList(json?.departures).forEach((x) => { const f = listed(x, toPlace(from)); if (f) all.push(f); });
    }
    listings.set(key, all);
  }
  const seen = new Set<string>();
  return listings.get(key)!
    .filter((f) => f.arr.iata === to.iata && !seen.has(f.id) && seen.add(f.id))
    .sort((a, b) => a.depSched - b.depSched);
}

/** The airports a flight number really flies between, from free community data. No key, but no times either. */
export async function knownRoute(airline: string, number: string): Promise<Airport[]> {
  const callsign = airlineFor(airline).icao + number;
  if (!/^[A-Z]{3}\d/.test(callsign)) return [];
  try {
    const r = await fetch(`https://vrs-standing-data.adsb.lol/routes/${callsign.slice(0, 2)}/${callsign}.json`);
    if (!r.ok) return [];
    const j = await r.json();
    await loadAirports();
    return asList(j._airports).map((a) => airportFor(a.iata ?? "")).filter((a): a is Airport => !!a);
  } catch {
    return [];
  }
}

/** Newer data for a tracked flight, keeping everything the user entered. */
export function mergeLive(old: Flight, next: Flight): Flight {
  const { seat, seatType, booking, cabin, reason, notes, notify, shared, liveActivity, leave, checklist, inbound, archived } = old;
  // The backup providers know less. What they don't mention stays as it was last known.
  if (next.source !== "aerodatabox") {
    const keep = { ...next };
    for (const k of ["depTerminal", "depGate", "arrTerminal", "arrGate", "baggage", "takeOff", "landing"] as const) (keep as any)[k] ??= old[k];
    if (!next.depEst && !next.depActual) { keep.depEst = old.depEst; keep.depActual = old.depActual; }
    if (!next.arrEst && !next.arrActual) { keep.arrEst = old.arrEst; keep.arrActual = old.arrActual; }
    if (next.apiStatus === "unknown") keep.apiStatus = old.apiStatus;
    next = keep;
  }
  const noSpot = (p: Place) => p.lat === 0 && p.lon === 0;
  return {
    ...next, id: old.id,
    dep: noSpot(next.dep) ? old.dep : next.dep, arr: noSpot(next.arr) ? old.arr : next.arr,
    aircraftModel: next.aircraftModel ?? old.aircraftModel, aircraftReg: next.aircraftReg ?? old.aircraftReg, icao24: next.icao24 ?? old.icao24,
    seat, seatType, booking, cabin, reason, notes, notify, shared, liveActivity, leave, checklist, inbound, archived,
    updates: [...(old.updates ?? []), ...changes(old, next)].slice(-40),
  };
}

const isLiveSource = (s: FlightSource): s is LiveSource => s === "aerodatabox" || s === "airlabs" || s === "aviationstack";
export const isReal = (f: Flight) => isLiveSource(f.source);

/** Latest data for one tracked flight, or null when the provider has no matching leg. */
export async function refreshFlight(f: Flight, manual = false): Promise<Flight | null> {
  if (!isLiveSource(f.source)) return null;
  const legs = await lookup(f.airline, f.number, localDate(f.depSched, f.dep.tz), manual);
  return legs.find((l) => l.dep.iata === f.dep.iata && l.arr.iata === f.arr.iata) ?? null;
}

/**
 * Minutes to wait between automatic refreshes, or null when none are needed.
 * Sized for the free plans: a long-haul trip on AeroDataBox costs about 50 of the 400 monthly units.
 */
export function refreshEvery(f: Flight, now: number): number | null {
  // Timed for the provider that will be asked, which can differ from the one that answered last.
  const source = isLiveSource(f.source) ? currentSource() : undefined;
  if (!source) return null;
  const p = phase(f, now);
  const until = (depTime(f) - now) / 3_600_000;
  const adbPlan = source === "aerodatabox";
  if (p === "cancelled") return null;
  if (p === "landed") {
    // A last look after landing for the actual time, gate and belt.
    const settled = f.apiStatus === "landed" || f.apiStatus === "arrived";
    if (settled) return null;
    const since = (now - arrTime(f)) / 3_600_000;
    if (since < 2) return adbPlan ? 30 : 60;
    // No connection at the time? Look once more within three days, so the log gets the real times.
    return adbPlan && since < 72 && Math.max(f.updatedAt, f.checkedAt ?? 0) < arrTime(f) + 2 * 3_600_000 ? 0 : null;
  }
  if (source === "airlabs") return until < 3 ? 30 : until < 12 ? 90 : null;
  if (until <= 0) return adbPlan ? 60 : 180;
  if (until < 3) return adbPlan ? 30 : 60;
  if (until < 8 && adbPlan) return 90;
  if (until < 24) return adbPlan ? 360 : 720;
  // The day-before check (about one lookup), then a weekly look for schedule changes in the last month.
  if (adbPlan && until < 36) return 720;
  if (adbPlan && until < 30 * 24) return 7 * 24 * 60;
  return null;
}

const INBOUND = "window-seat:inbound";

/** The flight this aircraft operates just before yours. One lookup (2 units), reused for two hours. */
export async function findInbound(f: Flight, maxAge = 2 * 3_600_000): Promise<Flight | null> {
  if (!isReal(f) || !f.aircraftReg || !getKey("aerodatabox")) return null;
  const now = Date.now();
  if (f.depSched - now > 24 * 3_600_000 || arrTime(f) < now) return null;
  const cache = read<Record<string, { at: number; reg: string; flight: Flight | null }>>(INBOUND, {});
  const hit = cache[f.id];
  if (hit && hit.reg === f.aircraftReg && now - hit.at < maxAge) return hit.flight;
  const json = await adb(`/flights/reg/${encodeURIComponent(f.aircraftReg.replace(/\s/g, ""))}/${localDate(f.depSched, f.dep.tz)}?withAircraftImage=false&withLocation=true&dateLocalRole=Both`, false);
  const flight = asList(json).map((x) => listed(x)).filter(isFlight)
    .filter((x) => x.arr.iata === f.dep.iata && x.arrSched <= f.depSched)
    .sort((a, b) => b.arrSched - a.arrSched)[0] ?? null;
  const fresh = Object.fromEntries(Object.entries(cache).filter(([, v]) => now - v.at < 2 * 3_600_000));
  localStorage.setItem(INBOUND, JSON.stringify({ ...fresh, [f.id]: { at: now, reg: f.aircraftReg, flight } }));
  return flight;
}


/* ------------------------------------------------------------------ Delay statistics (6 units each, only when asked) */

const DELAYS = "window-seat:delays";
/** Runs a lookup once and keeps the answer for a while, so opening a page again costs nothing. */
async function kept<T>(key: string, hours: number, load: () => Promise<T>): Promise<T> {
  const all = read<Record<string, { at: number; v: T }>>(DELAYS, {});
  if (all[key] && Date.now() - all[key].at < hours * 3_600_000) return all[key].v;
  const v = await load();
  const fresh = Object.fromEntries(Object.entries(read<typeof all>(DELAYS, {})).filter(([, x]) => Date.now() - x.at < 7 * 86_400_000));
  localStorage.setItem(DELAYS, JSON.stringify({ ...fresh, [key]: { at: Date.now(), v } }));
  return v;
}
export const keptDelay = <T,>(key: string, hours: number): T | null => {
  const x = read<Record<string, { at: number; v: T }>>(DELAYS, {})[key];
  return x && Date.now() - x.at < hours * 3_600_000 ? x.v : null;
};
const needAdb = (what: string) => { if (!getKey("aerodatabox")) throw hasAnyKey() ? new ApiError(`${what} needs an AeroDataBox key.`) : new NoKeyError(); };

/** "-00:12:30" -> -12.5 minutes. */
export function delayMinutes(s?: string | null): number | null {
  const m = s?.match(/^(-?)(?:(\d+)\.)?(\d+):(\d+)(?::(\d+))?/);
  return m ? (m[1] ? -1 : 1) * ((+(m[2] ?? 0)) * 1440 + +m[3] * 60 + +m[4] + +(m[5] ?? 0) / 60) : null;
}

export interface Forecast { flights: number; median: number; buckets: [string, number][] }
export const forecastKey = (f: Flight) => `fc-${f.airline}${f.number}-${f.arr.iata}`;
/** How this flight number arrived over the last 90 days. */
export function arrivalForecast(f: Flight): Promise<Forecast | null> {
  return kept(forecastKey(f), 72, async () => {
    needAdb("The arrival forecast");
    const j = await adb(`/flights/${f.airline}${f.number}/delays`, true, 6);
    await loadAirports();
    const all = asList(j?.destinations), icao = airportFor(f.arr.iata)?.icao;
    const rows = all.filter((x) => x.airportIcao === icao);
    const use = rows.length ? rows : all.length === 1 ? all : [];
    const n = [0, 0, 0, 0, 0];
    use.forEach((x) => asList(x.numFlightsDelayedBrackets).forEach((b) => {
      const from = delayMinutes(b.delayedFrom), to = delayMinutes(b.delayedTo);
      n[to !== null && to <= 0 ? 0 : (from ?? 0) < 15 ? 1 : from! < 30 ? 2 : from! < 45 ? 3 : 4] += b.num ?? 0;
    }));
    const sum = n.reduce((a, b) => a + b, 0);
    if (!sum) return null;
    const total = use.reduce((a, x) => a + (x.numConsideredFlights ?? 0), 0) || sum;
    const big = [...use].sort((a, b) => (b.numConsideredFlights ?? 0) - (a.numConsideredFlights ?? 0))[0];
    return { flights: total, median: Math.round(delayMinutes(big.medianDelay) ?? 0), buckets: ["Early", "On Time", "15m Late", "30m Late", "45m+ Late"].map((l, i) => [l, Math.round((n[i] / sum) * 100)]) };
  });
}

/** One aircraft by registration (1 unit). Null when the provider doesn't know it. */
export async function aircraftByReg(reg: string): Promise<any | null> {
  needAdb("Aircraft ages");
  return adb(`/aircrafts/reg/${encodeURIComponent(reg)}`, true, 1);
}

/** Departures and arrivals between two local times at an airport (at most 12 hours). 2 units. */
export async function fetchBoard(iata: string, from: string, to: string): Promise<any> {
  needAdb("The airport board");
  await loadAirports();
  return adb(`/flights/airports/iata/${iata}/${from}/${to}?direction=Both&withLeg=true&withCancelled=true&withCodeshared=false&withCargo=false&withPrivate=false`, true);
}

export interface AirportDelay { dep: DelaySide; arr: DelaySide }
export interface DelaySide { total: number; cancelled: number; median: number; index: number }
/** Delays at an airport over the last two hours. */
