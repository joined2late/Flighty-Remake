import type { Flight, Place } from "./types";
import { arrDelay, arrTime, depDelay, depTime, fmtDuration, fmtTime, phase, type Tone } from "./flight";
import { distanceKm } from "./geo";
import { airportFor } from "../data/airports";
import { buildFlight, place } from "./demo";

// Ported from the iPhone app (Shared/Trips.swift, Shared/Friendly.swift) so the demo behaves the same.

export interface Connection { inbound: Flight; outbound: Flight; airport: Place; time: number; tone: Tone; verdict: string }
export interface Trip { id: string; flights: Flight[] }

export function groupTrips(flights: Flight[]): Trip[] {
  const sorted = [...flights].sort((a, b) => depTime(a) - depTime(b));
  const trips: Trip[] = [];
  for (const f of sorted) {
    const t = trips[trips.length - 1];
    const last = t?.flights[t.flights.length - 1];
    if (t && last && last.arr.iata === f.dep.iata && depTime(f) > arrTime(last) && depTime(f) - arrTime(last) < 24 * 3600_000) {
      t.flights.push(f);
    } else {
      trips.push({ id: f.id, flights: [f] });
    }
  }
  return trips;
}

export function connections(trip: Trip): Connection[] {
  const out: Connection[] = [];
  for (let i = 0; i < trip.flights.length - 1; i++) {
    const inbound = trip.flights[i], outbound = trip.flights[i + 1];
    const time = depTime(outbound) - arrTime(inbound);
    const same = inbound.dep.tz.split("/")[0] === outbound.arr.tz.split("/")[0];
    const min = (same ? 40 : 75) * 60_000;
    const tone: Tone = time < min ? "red" : time < min + 30 * 60_000 ? "orange" : "green";
    out.push({ inbound, outbound, airport: inbound.arr, time, tone, verdict: tone === "red" ? "Tight connection" : tone === "orange" ? "Short connection" : "Comfortable connection" });
  }
  return out;
}

export interface TimelineEvent { title: string; detail: string; time: number; tz: string; icon: string; estimate: boolean }

export function timeline(f: Flight): TimelineEvent[] {
  const dz = f.dep.tz, az = f.arr.tz;
  const gate = [f.depTerminal && `Terminal ${f.depTerminal}`, f.depGate && `Gate ${f.depGate}`].filter(Boolean).join(", ");
  const arrGate = [f.arrTerminal && `Terminal ${f.arrTerminal}`, f.arrGate && `Gate ${f.arrGate}`].filter(Boolean).join(", ");
  const d = depTime(f), a = arrTime(f);
  return [
    { title: "Check-in closes", detail: f.dep.name, time: d - 60 * 60_000, tz: dz, icon: "person", estimate: true },
    { title: "Boarding", detail: gate || "Gate to be announced", time: d - 40 * 60_000, tz: dz, icon: "walk", estimate: true },
    { title: "Gate closes", detail: f.depGate ? `Gate ${f.depGate}` : "", time: d - 15 * 60_000, tz: dz, icon: "door", estimate: true },
    { title: "Pushback", detail: delayLabel(depDelay(f)), time: d, tz: dz, icon: "pushback", estimate: !f.depActual },
    { title: "Takeoff", detail: f.dep.city, time: f.depActual ?? d + 15 * 60_000, tz: dz, icon: "takeoff", estimate: !f.depActual },
    { title: "Landing", detail: f.arr.city, time: f.arrActual ?? a - 8 * 60_000, tz: az, icon: "landing", estimate: !f.arrActual },
    { title: "At the gate", detail: arrGate || delayLabel(arrDelay(f)), time: a, tz: az, icon: "door", estimate: !f.arrActual },
    { title: "Bags", detail: f.baggage ? `Belt ${f.baggage}` : "Belt to be announced", time: a + 25 * 60_000, tz: az, icon: "bag", estimate: true },
  ];
}

function delayLabel(min: number) {
  if (Math.abs(min) < 2) return "On time";
  return min > 0 ? `${fmtDuration(min * 60_000)} late` : `${fmtDuration(-min * 60_000)} early`;
}

export function timeZoneChange(f: Flight): string {
  const off = (tz: string, t: number) => {
    const s = new Intl.DateTimeFormat("en-US", { timeZone: tz, timeZoneName: "longOffset" }).format(t);
    const m = s.match(/GMT([+-])(\d{2}):?(\d{2})?/);
    return m ? (m[1] === "-" ? -1 : 1) * (+m[2] + +(m[3] ?? 0) / 60) : 0;
  };
  const d = off(f.arr.tz, arrTime(f)) - off(f.dep.tz, depTime(f));
  if (d === 0) return "Same time zone";
  return `${d > 0 ? "+" : "−"}${Math.abs(d)}h time change`;
}

/** Short, factual status line (same wording as the app). */
export function statusLine(f: Flight, now: number): string {
  const p = phase(f, now);
  switch (p) {
    case "cancelled": return "Cancelled. Contact the airline to rebook.";
    case "diverted": return "Diverted. Waiting for an update.";
    case "landed": return f.baggage ? `Arrived. Bags at belt ${f.baggage}.` : f.arrGate ? `Arrived at gate ${f.arrGate}.` : "Arrived.";
    case "enroute":
    case "departed": return arrTime(f) - now < 40 * 60_000 ? `Descending into ${f.arr.city}.` : `En route to ${f.arr.city}.`;
    case "boarding": return f.depGate ? `Boarding at gate ${f.depGate}.` : "Boarding.";
    default:
      if (depDelay(f) >= 15) return `Delayed ${fmtDuration(depDelay(f) * 60_000)}.`;
      return f.depGate ? `Departs from gate ${f.depGate}.` : "On schedule.";
  }
}

export const terminalShort = (t: string) => (/^\d+$/.test(t) ? `T${t}` : `Terminal ${t}`);

/** Demo inbound plane: a believable earlier leg into the departure airport. */
export function demoInbound(f: Flight): Flight | null {
  const dep = airportFor(f.dep.iata);
  if (!dep) return null;
  const options = ["MEL", "BNE", "AKL", "SIN", "PER", "ADL"].map((c) => airportFor(c)!).filter((a) => a.iata !== f.dep.iata);
  const origin = options[f.id.length % options.length];
  const arrive = f.depSched - 95 * 60_000;
  const block = (distanceKm(origin, dep) / 830) * 3600_000 + 35 * 60_000;
  return buildFlight(f.airline, String((parseInt(f.number) || 100) + 1), place(origin), place(dep), arrive - block);
}

export const fmtLocal = (t: number, tz: string) => fmtTime(t, tz);
