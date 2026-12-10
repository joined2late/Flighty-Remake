import type { Flight, FlightStatus } from "./types";
import { bearing, distanceKm, interpolate } from "./geo";
import { airlineFor } from "../data/airlines";

export const depTime = (f: Flight) => f.depActual ?? f.depEst ?? f.depSched;
/** Without an arrival estimate, a late departure moves the arrival by the same time, so the flight doesn't look landed while it's still flying. */
export const arrTime = (f: Flight) => f.arrActual ?? f.arrEst ?? f.arrSched + Math.max(0, depTime(f) - f.depSched);
export const flightCode = (f: Flight) => `${f.airline} ${f.number}`;
export const airlineName = (f: Flight) => airlineFor(f.airline).name;

export type Phase = "scheduled" | "boarding" | "departed" | "enroute" | "landed" | "cancelled" | "diverted";

/** Where the flight is right now. Uses the API status when there is one, otherwise the clock. */
export function phase(f: Flight, now: number): Phase {
  const s: FlightStatus | undefined = f.apiStatus;
  if (s === "cancelled") return "cancelled";
  if (s === "diverted") return "diverted";
  if (s === "landed" || s === "arrived" || f.arrActual) return "landed";
  const d = depTime(f), a = arrTime(f);
  // Saved API statuses age: once the clock passes the next milestone, trust the clock.
  if (s === "enroute" || s === "approaching" || s === "departed") return now >= a ? "landed" : s === "departed" ? "departed" : "enroute";
  if ((s === "boarding" || s === "gateclosed") && now < d + 15 * 60_000) return "boarding";
  if (now >= a) return "landed";
  if (now >= d + 15 * 60_000) return "enroute";
  if (now >= d) return "departed";
  if (now >= d - 40 * 60_000) return "boarding";
  return "scheduled";
}

export function progress(f: Flight, now: number): number {
  const p = phase(f, now);
  if (p === "landed") return 1;
  if (p === "scheduled" || p === "boarding" || p === "cancelled") return 0;
  if (f.live && f.live.source !== "estimate" && now - f.live.at < 20 * 60_000) {
    const total = distanceKm(f.dep, f.arr);
    const left = distanceKm(f.live, f.arr);
    if (total > 0) return Math.min(1, Math.max(0, 1 - left / total));
  }
  const d = depTime(f), a = arrTime(f);
  return Math.min(1, Math.max(0, (now - d) / (a - d)));
}

/** Plane position and heading: live when known, otherwise estimated along the great circle. */
export function planePosition(f: Flight, now: number): { lon: number; lat: number; heading: number; live: boolean } {
  const t = progress(f, now);
  const p = interpolate(f.dep, f.arr, t);
  const ahead = interpolate(f.dep, f.arr, Math.min(1, t + 0.01));
  const heading = bearing(p, ahead);
  if (f.live && f.live.source !== "estimate" && now - f.live.at < 20 * 60_000) {
    return { lon: f.live.lon, lat: f.live.lat, heading: f.live.track ?? heading, live: true };
  }
  return { lon: p[0], lat: p[1], heading, live: false };
}

export type Tone = "green" | "orange" | "red" | "blue" | "neutral";

/** Minutes late (positive) or early (negative) against the schedule. */
export const depDelay = (f: Flight) => Math.round((depTime(f) - f.depSched) / 60_000);
export const arrDelay = (f: Flight) => Math.round((arrTime(f) - f.arrSched) / 60_000);

export function delayTone(min: number): Tone {
  if (min >= 45) return "red";
  if (min >= 15) return "orange";
  return "green";
}

export function delayText(min: number): string {
  if (Math.abs(min) < 2) return "On time";
  const v = fmtDuration(Math.abs(min) * 60_000);
  return min > 0 ? `${v} late` : `${v} early`;
}

/** Headline + countdown used in lists and the detail screen. */
export function headline(f: Flight, now: number): { title: string; countdown: string; label: string; tone: Tone } {
  const p = phase(f, now);
  const dd = depDelay(f), ad = arrDelay(f);
  switch (p) {
    case "cancelled":
      return { title: "Cancelled", countdown: "Cancelled", label: "check with airline", tone: "red" };
    case "diverted":
      return { title: "Diverted", countdown: "Diverted", label: "check with airline", tone: "red" };
    case "landed": {
      const ago = now - arrTime(f);
      return { title: `Landed ${fmtAgo(ago)}`, countdown: fmtDuration(ago), label: "since landing", tone: delayTone(ad) };
    }
    case "enroute":
    case "departed": {
      const left = arrTime(f) - now;
      return { title: `Landing in ${fmtDuration(left)}`, countdown: fmtDuration(left), label: "until landing", tone: delayTone(ad) };
    }
    case "boarding":
      return { title: "Boarding now", countdown: fmtDuration(Math.max(0, depTime(f) - now)), label: "until departure", tone: delayTone(dd) };
    default: {
      const until = depTime(f) - now;
      return { title: `Gate Departure in ${fmtDuration(until)}`, countdown: fmtDuration(until), label: "until departure", tone: dd >= 15 ? delayTone(dd) : "neutral" };
    }
  }
}

export function phaseLabel(f: Flight, now: number): string {
  return ({
    scheduled: "Scheduled",
    boarding: "Boarding",
    departed: "Departed",
    enroute: "In the air",
    landed: "Landed",
    cancelled: "Cancelled",
    diverted: "Diverted",
  } as const)[phase(f, now)];
}

export function fmtDuration(ms: number): string {
  const m = Math.max(0, Math.round(ms / 60_000));
  if (m < 60) return `${m}m`;
  const h = Math.floor(m / 60);
  if (h < 48) return `${h}h ${m % 60}m`;
  const d = Math.floor(h / 24);
  if (d < 7) return `${d}d ${h % 24}h`;
  return `${d} days`;
}

export function fmtAgo(ms: number): string {
  return ms < 60_000 ? "just now" : `${fmtDuration(ms)} ago`;
}

export function fmtTime(ms: number, tz: string): string {
  return new Intl.DateTimeFormat("en-AU", { hour: "numeric", minute: "2-digit", timeZone: tz }).format(ms).replace(" ", " ").toLowerCase();
}

export function fmtDate(ms: number, tz: string, opts: Intl.DateTimeFormatOptions = { weekday: "short", day: "numeric", month: "short" }): string {
  return new Intl.DateTimeFormat("en-AU", { ...opts, timeZone: tz }).format(ms);
}

export function relDay(ms: number, tz: string, now: number): string {
  const day = (t: number) => new Intl.DateTimeFormat("en-CA", { timeZone: tz }).format(t);
  if (day(ms) === day(now)) return "Today";
  if (day(ms) === day(now + 86_400_000)) return "Tomorrow";
  if (day(ms) === day(now - 86_400_000)) return "Yesterday";
  return fmtDate(ms, tz);
}

export function fmtDistance(km: number, units: "km" | "mi"): string {
  const v = units === "mi" ? km * 0.621371 : km;
  return `${Math.round(v).toLocaleString("en-AU")} ${units}`;
}

export const toneColor: Record<Tone, string> = {
  green: "var(--green)",
  orange: "var(--orange)",
  red: "var(--red)",
  blue: "var(--blue)",
  neutral: "var(--label)",
};
