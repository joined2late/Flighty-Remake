import type { Flight, Place } from "./types";
import { arrTime, depDelay, depTime, fmtDate, fmtDuration, fmtTime, phase } from "./flight";
import { airportFor } from "../data/airports";
import { airlineFor } from "../data/airlines";
import { connections } from "./extras";
import { airportDelays, findInbound, getKey } from "./api";
import { changes, notify } from "./more";

// Same checks as the iPhone app (App/Services/Monitor.swift). Real data only; nothing here guesses a delay.

const HOUR = 3_600_000;

/** Hours before departure that online check-in usually opens. */
export const checkInHours = (airline: string) => (["EK", "SQ", "CX"].includes(airline) ? 48 : 24);
export const checkInOpens = (f: Flight) => f.depSched - checkInHours(f.airline) * HOUR;
/** A web search for the airline's own check-in page (there is no list of airline check-in addresses). */
export const checkInUrl = (f: Flight) => `https://www.google.com/search?q=${encodeURIComponent(`${airlineFor(f.airline).name} online check-in`)}`;

export function isInternational(f: Flight): boolean {
  const a = airportFor(f.dep.iata)?.country, b = airportFor(f.arr.iata)?.country;
  if (a && b) return a !== b;
  return f.dep.tz.split("/")[0] !== f.arr.tz.split("/")[0];
}

export interface InboundLeg { code: string; from: Place; arrSched: number; arrTime: number; landed: boolean; cancelled: boolean; checkedAt: number; reg?: string }

/** Shortest usual time on the ground: about 30 minutes for narrow-body jets, 60 for wide-bodies. */
export function turnaround(f: Flight): number {
  const m = (f.aircraftModel ?? "").toLowerCase();
  return (["330", "340", "350", "380", "747", "767", "777", "787"].some((k) => m.includes(k)) ? 60 : 30) * 60_000;
}

/** How late this flight would leave if the inbound plane lands when expected and has a normal turnaround. */
export function inboundLate(f: Flight, now = Date.now()): number | null {
  const i = f.inbound;
  if (!i || i.landed || i.cancelled || !["scheduled", "boarding"].includes(phase(f, now))) return null;
  // Past its expected time and still not reported as landed: it can't be here before now.
  const late = Math.max(i.arrTime, now) + turnaround(f) - depTime(f);
  return late >= 10 * 60_000 ? late : null;
}

const TOLD = "window-seat:told";
/** True the second time it's asked about the same event. */
export function alreadyTold(key: string): boolean {
  let told: string[] = [];
  try { told = JSON.parse(localStorage.getItem(TOLD) ?? "[]"); } catch { /* start again */ }
  if (told.includes(key)) return true;
  localStorage.setItem(TOLD, JSON.stringify([...told, key].slice(-300)));
  return false;
}

const code = (f: Flight) => `${f.airline} ${f.number}`;

/** Day-before check: the refresh 8 to 36 hours before departure says what it found, once, even when nothing changed. */
export function dayBefore(old: Flight, next: Flight, now = Date.now()): boolean {
  const until = depTime(next) - now;
  if (next.notify === false || until < 8 * HOUR || until > 36 * HOUR || phase(next, now) !== "scheduled" || alreadyTold(`${next.id}-daybefore`)) return false;
  const found = changes(old, next).map((x) => x.text);
  const parts = [`Departs ${fmtDate(depTime(next), next.dep.tz, { weekday: "short" })} ${fmtTime(depTime(next), next.dep.tz)}`];
  if (next.depTerminal) parts.push(`Terminal ${next.depTerminal}`);
  parts.push(depDelay(next) >= 5 ? `${fmtDuration(depDelay(next) * 60_000)} late` : "on time");
  notify(`${code(next)} · Day-before check`, `${parts.join(", ")}. ${found.length ? `Changed: ${found.join("; ")}.` : "No changes found."}`);
  return true;
}

const INB = "window-seat:inbound-check";
/** Due for an automatic inbound lookup (2 units): from 8 hours before departure, every 90 minutes, every 45 in the last 3 hours. */
function inboundDue(f: Flight, now: number): boolean {
  if (f.source !== "aerodatabox" || f.archived || !f.aircraftReg || !getKey("aerodatabox") || !["scheduled", "boarding"].includes(phase(f, now))) return false;
  const until = depTime(f) - now;
  if (until < 15 * 60_000 || until > 8 * HOUR) return false;
  // Another aircraft was assigned: what is known about the old one says nothing any more.
  if (f.inbound && f.inbound.reg !== f.aircraftReg) return true;
  if (f.inbound?.landed) return false;
  const last = Number(localStorage.getItem(`${INB}:${f.id}`) ?? 0);
  return now - last >= (until < 3 * HOUR ? 45 : 90) * 60_000;
}

/** The inbound plane, delays at the departure airport and tight connections for my flights. */
export async function runMonitors(flights: Flight[], save: (id: string, patch: Partial<Flight>) => void, now = Date.now()) {
  for (const f of flights) {
    if (!inboundDue(f, now)) continue;
    localStorage.setItem(`${INB}:${f.id}`, String(now));
    const i = await findInbound(f, 40 * 60_000).catch(() => null);
    if (!i) { if (f.inbound && f.inbound.reg !== f.aircraftReg) save(f.id, { inbound: undefined }); continue; }
    const leg: InboundLeg = { code: code(i), from: i.dep, arrSched: i.arrSched, arrTime: arrTime(i), landed: i.apiStatus === "landed" || i.apiStatus === "arrived", cancelled: i.apiStatus === "cancelled", checkedAt: now, reg: f.aircraftReg };
    save(f.id, { inbound: leg });
    const g = { ...f, inbound: leg };
    if (f.notify === false) continue;
    const late = inboundLate(g, now);
    if (late && !alreadyTold(`${f.id}-inb-${Math.floor(late / 900_000)}`)) {
      notify(`${code(f)} · Your plane is running late`, `${leg.code} from ${leg.from.city} is due at ${fmtTime(leg.arrTime, f.dep.tz)}. At that time ${code(f)} would leave about ${fmtDuration(late)} late. The airline may not have announced a delay yet.`);
    } else if (leg.landed && depTime(f) > now && !alreadyTold(`${f.id}-inb-landed`)) {
      notify(`${code(f)} · Your plane has arrived`, `${leg.code} from ${leg.from.city} landed at ${f.dep.iata}.`);
    }
  }
  for (const f of flights) {
    const until = depTime(f) - now;
    if (f.source !== "aerodatabox" || f.archived || f.notify === false || phase(f, now) !== "scheduled" || until < 2 * HOUR || until > 4 * HOUR || !getKey("aerodatabox")) continue;
    if (alreadyTold(`${f.id}-apdelay`)) continue;
    const d = await airportDelays(f.dep.iata, false).catch(() => null);
    const s = d?.dep;
    if (!s || (s.index < 2 && s.cancelled < 3)) continue;
    const word = s.index >= 3.5 ? "Major delays" : s.index >= 2 ? "Some delays" : "Cancellations";
    notify(`${code(f)} · Delays at ${f.dep.city}`, `${word} at ${f.dep.iata} over the last two hours${s.median >= 5 ? `, departures about ${fmtDuration(s.median * 60_000)} late` : ""}${s.cancelled ? `, ${s.cancelled} cancelled` : ""}.`);
  }
  // Paired by planned times, so a pair stays a pair when the first one is now expected to land after the second one leaves.
  const list = flights.filter((f) => !f.archived && arrTime(f) > now && f.apiStatus !== "cancelled").sort((a, b) => a.depSched - b.depSched);
  for (let n = 0; n + 1 < list.length; n++) {
    const a = list[n], b = list[n + 1], gap = b.depSched - a.arrSched;
    if (a.arr.iata !== b.dep.iata || gap <= 0 || gap >= 24 * HOUR || !["scheduled", "boarding"].includes(phase(b, now))) continue;
    for (const c of connections({ id: a.id, flights: [a, b] })) {
      if (c.tone !== "red" || c.inbound.notify === false || alreadyTold(`${c.outbound.id}-conn-${Math.floor(c.time / 900_000)}`)) continue;
      const same = c.inbound.dep.tz.split("/")[0] === c.outbound.arr.tz.split("/")[0];
      notify(`${code(c.outbound)} · Connection at risk`, c.time <= 0 ? `${code(c.inbound)} is now expected to land after ${code(c.outbound)} leaves.`
        : `${fmtDuration(c.time)} at ${c.airport.iata} between ${code(c.inbound)} and ${code(c.outbound)}. A change of planes like this usually needs about ${same ? "40m" : "1h 15m"}.`);
    }
  }
}
