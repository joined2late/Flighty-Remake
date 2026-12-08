import type { Flight, FlightStatus, LivePosition, Place } from "./types";
import { airportFor } from "../data/airports";
import { distanceKm } from "./geo";

// Live data goes through the local relay in vite.config.ts:
//   /api/adb/...      -> AeroDataBox (schedules, status, gates, delays, aircraft)
//   /api/opensky/...  -> OpenSky Network (live ADS-B position by aircraft hex code)
//   /api/health       -> which keys are configured

export interface Health {
  aerodatabox: boolean;
  opensky: boolean;
  reachable: boolean;
}

export async function health(): Promise<Health> {
  try {
    const r = await fetch("/api/health");
    if (!r.ok) throw new Error();
    return { ...(await r.json()), reachable: true };
  } catch {
    return { aerodatabox: false, opensky: false, reachable: false };
  }
}

export class ApiError extends Error {}

const STATUS: Record<string, FlightStatus> = {
  expected: "scheduled",
  unknown: "unknown",
  checkin: "checkin",
  boarding: "boarding",
  gateclosed: "gateclosed",
  departed: "departed",
  delayed: "scheduled",
  enroute: "enroute",
  approaching: "approaching",
  arrived: "arrived",
  landed: "landed",
  canceled: "cancelled",
  canceleduncertain: "cancelled",
  diverted: "diverted",
};

const time = (t: any): number | undefined => {
  const s: string | undefined = t?.utc;
  if (!s) return undefined;
  const ms = Date.parse(s.replace(" ", "T").replace(/Z?$/, "Z"));
  return Number.isNaN(ms) ? undefined : ms;
};

function toPlace(side: any): Place {
  const a = side?.airport ?? {};
  const known = a.iata ? airportFor(a.iata) : undefined;
  return {
    iata: a.iata ?? a.icao ?? "???",
    name: a.shortName ?? a.name ?? known?.name ?? "",
    city: a.municipalityName ?? known?.city ?? a.name ?? "",
    lat: a.location?.lat ?? known?.lat ?? 0,
    lon: a.location?.lon ?? known?.lon ?? 0,
    tz: a.timeZone ?? known?.tz ?? "UTC",
  };
}

function toFlight(raw: any, airline: string, number: string): Flight {
  const dep = toPlace(raw.departure);
  const arr = toPlace(raw.arrival);
  const depSched = time(raw.departure?.scheduledTime) ?? Date.now();
  const arrSched = time(raw.arrival?.scheduledTime) ?? depSched + 2 * 3_600_000;
  const status = STATUS[String(raw.status ?? "").toLowerCase()] ?? "unknown";
  const landed = status === "landed" || status === "arrived";
  const departed = landed || ["departed", "enroute", "approaching"].includes(status);
  const depRev = time(raw.departure?.revisedTime) ?? time(raw.departure?.predictedTime);
  const arrRev = time(raw.arrival?.revisedTime) ?? time(raw.arrival?.predictedTime);
  const loc = raw.location;
  const live: LivePosition | undefined =
    loc?.lat != null
      ? {
          lat: loc.lat,
          lon: loc.lon,
          altitudeFt: loc.altitude?.feet ?? loc.pressureAltitude?.feet,
          speedKt: loc.groundSpeed?.kt,
          track: loc.trueTrack?.deg,
          at: time({ utc: loc.reportedAtUtc }) ?? Date.now(),
          source: "aerodatabox",
        }
      : undefined;
  const dateLocal = String(raw.departure?.scheduledTime?.local ?? "").slice(0, 10);
  return {
    id: `${airline}${number}-${dateLocal}-${dep.iata}`,
    airline,
    number,
    dep,
    arr,
    depSched,
    depEst: depRev,
    depActual: departed ? time(raw.departure?.runwayTime) ?? depRev : undefined,
    arrSched,
    arrEst: arrRev,
    arrActual: landed ? time(raw.arrival?.runwayTime) ?? arrRev : undefined,
    depTerminal: raw.departure?.terminal,
    depGate: raw.departure?.gate,
    arrTerminal: raw.arrival?.terminal,
    arrGate: raw.arrival?.gate,
    baggage: raw.arrival?.baggageBelt,
    aircraftModel: raw.aircraft?.model,
    aircraftReg: raw.aircraft?.reg,
    icao24: raw.aircraft?.modeS?.toLowerCase(),
    apiStatus: status,
    live,
    distanceKm: Math.round(raw.greatCircleDistance?.km ?? distanceKm(dep, arr)),
    source: "live",
    updatedAt: Date.now(),
  };
}

/** All legs of a flight number departing on a local date (YYYY-MM-DD). */
export async function searchLive(airline: string, number: string, date: string): Promise<Flight[]> {
  const r = await fetch(`/api/adb/flights/number/${airline}${number}/${date}?withAircraftImage=false&withLocation=true`);
  if (r.status === 204) return [];
  if (r.status === 401 || r.status === 403) throw new ApiError("The AeroDataBox key was rejected. Check AERODATABOX_KEY in .env.");
  if (r.status === 429) throw new ApiError("AeroDataBox rate limit reached. Try again in a minute.");
  if (!r.ok) throw new ApiError(`Flight lookup failed (${r.status}).`);
  const json = await r.json();
  return (Array.isArray(json) ? json : [json]).map((x) => toFlight(x, airline, number));
}

/** Latest data for one tracked flight, keeping the user's own fields. */
export async function refreshLive(f: Flight): Promise<Flight> {
  const date = new Intl.DateTimeFormat("en-CA", { timeZone: f.dep.tz }).format(f.depSched);
  const legs = await searchLive(f.airline, f.number, date);
  const leg = legs.find((l) => l.dep.iata === f.dep.iata && l.arr.iata === f.arr.iata) ?? legs[0];
  if (!leg) return f;
  const next: Flight = { ...leg, id: f.id, seat: f.seat, booking: f.booking, notify: f.notify, shared: f.shared };
  if (next.icao24) {
    const pos = await openskyPosition(next.icao24).catch(() => undefined);
    if (pos && (!next.live || pos.at > next.live.at)) next.live = pos;
  }
  return next;
}

/** Live ADS-B position from OpenSky, by the aircraft's 24-bit hex address. */
export async function openskyPosition(icao24: string): Promise<LivePosition | undefined> {
  const r = await fetch(`/api/opensky/states/all?icao24=${encodeURIComponent(icao24)}`);
  if (!r.ok) return undefined;
  const json = await r.json();
  const s = json?.states?.[0];
  if (!s || s[5] == null || s[6] == null || s[8] === true) return undefined;
  return {
    lon: s[5],
    lat: s[6],
    altitudeFt: s[7] != null ? Math.round(s[7] * 3.28084) : undefined,
    speedKt: s[9] != null ? Math.round(s[9] * 1.94384) : undefined,
    track: s[10] ?? undefined,
    at: (s[4] ?? json.time) * 1000,
    source: "opensky",
  };
}
