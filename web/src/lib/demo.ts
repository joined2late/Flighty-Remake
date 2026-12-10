import type { Flight, Friend, Place } from "./types";
import { AIRPORTS, airportFor, type Airport } from "../data/airports";
import { distanceKm } from "./geo";

// Demo mode: realistic flights generated from the flight number and date, with times
// set relative to "now" so they board, take off and land while you watch.

const H = 3_600_000;
const M = 60_000;

export function hash(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}

export const place = (a: Airport): Place => ({ iata: a.iata, name: a.name, city: a.city, lat: a.lat, lon: a.lon, tz: a.tz });

/** Known demo schedules: flight -> [from, to, local departure "HH:MM", aircraft]. */
const SCHEDULE: Record<string, [string, string, string, string]> = {
  QF1: ["SYD", "LHR", "15:55", "Airbus A380-800"],
  QF2: ["LHR", "SYD", "20:15", "Airbus A380-800"],
  QF11: ["SYD", "LAX", "09:50", "Airbus A380-800"],
  QF12: ["LAX", "SYD", "22:40", "Airbus A380-800"],
  QF9: ["PER", "LHR", "18:05", "Boeing 787-9"],
  QF25: ["SYD", "NRT", "08:55", "Airbus A330-300"],
  QF401: ["SYD", "MEL", "06:00", "Boeing 737-800"],
  QF500: ["SYD", "BNE", "07:00", "Boeing 737-800"],
  VA1: ["SYD", "LAX", "10:00", "Boeing 777-300ER"],
  VA815: ["SYD", "MEL", "19:25", "Boeing 737-800"],
  VA924: ["SYD", "OOL", "08:30", "Boeing 737-8"],
  JQ501: ["SYD", "OOL", "11:45", "Airbus A321neo"],
  NZ104: ["SYD", "AKL", "13:15", "Airbus A321neo"],
  NZ124: ["MEL", "AKL", "06:40", "Airbus A320neo"],
  NZ5: ["AKL", "LAX", "19:30", "Boeing 787-9"],
  EK413: ["SYD", "DXB", "21:15", "Airbus A380-800"],
  SQ222: ["SYD", "SIN", "16:05", "Airbus A350-900"],
  UA863: ["SYD", "SFO", "11:00", "Boeing 787-9"],
  DL40: ["SYD", "LAX", "22:15", "Airbus A350-900"],
  CX100: ["SYD", "HKG", "10:00", "Airbus A350-1000"],
  BA15: ["LHR", "SIN", "21:25", "Boeing 777-300ER"],
};

const AIRCRAFT = ["Airbus A320neo", "Boeing 737-800", "Airbus A321neo", "Boeing 787-9", "Airbus A350-900", "Boeing 777-300ER", "Airbus A330-300"];

/** UTC epoch for a wall-clock time in a time zone. */
export function zonedToUtc(dateStr: string, hhmm: string, tz: string): number {
  const [y, mo, d] = dateStr.split("-").map(Number);
  const [h, mi] = hhmm.split(":").map(Number);
  const guess = Date.UTC(y, mo - 1, d, h, mi);
  return guess - tzOffset(tz, guess);
}

function tzOffset(tz: string, at: number): number {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("en-US", { timeZone: tz, hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", second: "2-digit" })
      .formatToParts(at)
      .map((p) => [p.type, p.value]),
  );
  const asUtc = Date.UTC(+parts.year, +parts.month - 1, +parts.day, +parts.hour, +parts.minute, +parts.second);
  return asUtc - at;
}

export function localDate(ms: number, tz: string): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone: tz }).format(ms);
}

function routeFor(airline: string, number: string): [Airport, Airport, string, string] {
  const known = SCHEDULE[airline + number];
  if (known) return [airportFor(known[0])!, airportFor(known[1])!, known[2], known[3]];
  const h = hash(airline + number);
  const home = AIRPORTS.filter((a) => ["AU", "NZ"].includes(a.country));
  const from = (h % 3 === 0 ? AIRPORTS : home)[h % (h % 3 === 0 ? AIRPORTS.length : home.length)];
  let to = AIRPORTS[(h >>> 7) % AIRPORTS.length];
  if (to.iata === from.iata) to = AIRPORTS[((h >>> 7) + 1) % AIRPORTS.length];
  const hh = 6 + ((h >>> 3) % 16), mm = ((h >>> 11) % 12) * 5;
  return [from, to, `${String(hh).padStart(2, "0")}:${String(mm).padStart(2, "0")}`, AIRCRAFT[(h >>> 5) % AIRCRAFT.length]];
}

export function blockTime(from: Place, to: Place): number {
  return Math.round((distanceKm(from, to) / 830) * H + 35 * M);
}

/** Builds a demo flight leaving at a given UTC time. */
export function buildFlight(airline: string, number: string, from: Place, to: Place, depSched: number, extra: Partial<Flight> = {}): Flight {
  const h = hash(airline + number + localDate(depSched, from.tz));
  const delay = h % 6 === 0 ? 25 * M : h % 11 === 0 ? 55 * M : 0;
  const arrSched = depSched + blockTime(from, to);
  const arrEarly = delay === 0 && h % 4 === 0 ? -8 * M : 0;
  const [, , , model] = routeFor(airline, number);
  return {
    id: `${airline}${number}-${localDate(depSched, from.tz)}-${from.iata}`,
    airline,
    number,
    dep: from,
    arr: to,
    depSched,
    depEst: depSched + delay,
    arrSched,
    arrEst: arrSched + delay + arrEarly,
    depTerminal: from.iata === "SYD" && distanceKm(from, to) < 2500 ? (airline === "QF" ? "3" : "2") : "1",
    depGate: String(8 + (h % 50)),
    arrTerminal: ["B", "1", "2", "3", "A"][(h >>> 4) % 5],
    arrGate: String(1 + ((h >>> 9) % 160)),
    baggage: String(1 + ((h >>> 13) % 12)),
    aircraftModel: model,
    aircraftReg: `VH-${String.fromCharCode(65 + (h % 26), 65 + ((h >>> 5) % 26), 65 + ((h >>> 10) % 26))}`,
    distanceKm: Math.round(distanceKm(from, to)),
    source: "demo",
    updatedAt: Date.now(),
    ...extra,
  };
}

/** Flights matching a flight number on the given local date and the three days after. */
export function demoSearch(airline: string, number: string, startDate: string): Flight[] {
  const [from, to, hhmm] = routeFor(airline, number);
  const out: Flight[] = [];
  const start = new Date(startDate + "T12:00:00Z").getTime();
  for (let i = 0; i < 4; i++) {
    const date = new Date(start + i * 86_400_000).toISOString().slice(0, 10);
    out.push(buildFlight(airline, number, place(from), place(to), zonedToUtc(date, hhmm, from.tz)));
  }
  return out;
}

/** Starting data so every screen has something in it. */
export function seed(now: number): { flights: Flight[]; friends: Friend[] } {
  const ap = (c: string) => place(airportFor(c)!);
  const qf11 = buildFlight("QF", "11", ap("SYD"), ap("LAX"), now - 6 * H - 8 * M, { seat: "54A", booking: "QX7J2P", notify: true, shared: true });
  qf11.depEst = qf11.depSched + 8 * M;
  qf11.depActual = qf11.depEst;
  qf11.arrEst = qf11.arrSched - 8 * M;
  const va815 = buildFlight("VA", "815", ap("SYD"), ap("MEL"), now + 52 * H, { seat: "12F", notify: true });
  va815.depEst = va815.depSched + 25 * M;
  va815.arrEst = va815.arrSched + 25 * M;
  const nz = buildFlight("NZ", "124", ap("MEL"), ap("AKL"), now + 8 * 24 * H + 3 * H, { seat: "3A" });
  nz.depEst = nz.depSched; nz.arrEst = nz.arrSched;

  // Past trips for History.
  const past: [string, string, string, string, number][] = [
    ["VA", "815", "SYD", "MEL", 20], ["VA", "816", "MEL", "SYD", 22], ["QF", "11", "SYD", "LAX", 41], ["QF", "12", "LAX", "SYD", 55],
    ["VA", "815", "SYD", "MEL", 70], ["VA", "830", "MEL", "SYD", 73], ["NZ", "124", "MEL", "AKL", 98], ["NZ", "123", "AKL", "MEL", 104],
    ["JQ", "501", "SYD", "OOL", 130], ["JQ", "504", "OOL", "SYD", 134], ["SQ", "222", "SYD", "SIN", 160], ["SQ", "211", "SIN", "SYD", 170],
    ["VA", "815", "SYD", "MEL", 200], ["VA", "830", "MEL", "SYD", 202], ["QF", "11", "SYD", "LAX", 260], ["QF", "12", "LAX", "SYD", 268],
    ["EK", "413", "SYD", "DXB", 330], ["EK", "412", "DXB", "SYD", 345], ["VA", "815", "SYD", "MEL", 400], ["CX", "100", "SYD", "HKG", 470],
    ["CX", "101", "HKG", "SYD", 478], ["QF", "401", "SYD", "MEL", 520], ["QF", "500", "SYD", "BNE", 560], ["QF", "537", "BNE", "SYD", 563],
  ];
  const history = past.map(([al, no, f, t, daysAgo]) => {
    const fl = buildFlight(al, no, ap(f), ap(t), now - daysAgo * 24 * H - 3 * H);
    fl.depActual = fl.depEst; fl.arrActual = fl.arrEst;
    return fl;
  });

  const friend = (id: string, name: string, color: string, f: Flight): Friend => ({ id, name, color, flights: [f] });
  const jl = buildFlight("QF", "1", ap("SYD"), ap("SIN"), now - 3 * H);
  const ps = buildFlight("JQ", "501", ap("SYD"), ap("OOL"), now - 20 * M);
  ps.depEst = ps.depSched; ps.depActual = ps.depSched; ps.arrEst = ps.arrSched;
  const tn = buildFlight("VA", "1", ap("SYD"), ap("LAX"), now + 22 * H);
  const mc = buildFlight("NZ", "104", ap("SYD"), ap("AKL"), now + 3 * 24 * H);
  return {
    flights: [qf11, va815, nz, ...history],
    friends: [
      friend("f1", "Jamie Lee", "#30D158", jl),
      friend("f2", "Priya Shah", "#64D2FF", ps),
      friend("f3", "Tom Nguyen", "#FF9F0A", tn),
      friend("f4", "Mia Chen", "#BF5AF2", mc),
    ],
  };
}
