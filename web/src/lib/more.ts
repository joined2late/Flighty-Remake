import type { Flight, Friend, FlightUpdate } from "./types";
import { arrDelay, arrTime, depDelay, depTime, fmtDuration, fmtTime } from "./flight";
import { airportFor, loadAirports, type Airport } from "../data/airports";
import { airlineFor, parseFlightNumber } from "../data/airlines";
import { buildFlight, place, zonedToUtc } from "./demo";
import { knownRoute } from "./api";

/* ------------------------------------------------------------------ Updates: what changed on a flight */

export function changes(old: Flight, next: Flight, at = Date.now()): FlightUpdate[] {
  const out: FlightUpdate[] = [];
  const add = (text: string, tone: FlightUpdate["tone"] = "blue") => out.push({ at, text, tone });
  if (next.apiStatus !== old.apiStatus) {
    const s = ({ boarding: "Boarding", gateclosed: "Gate closed", departed: "Departed", landed: "Landed", arrived: "Arrived at the gate", cancelled: "Cancelled", diverted: "Diverted" } as Record<string, string>)[next.apiStatus ?? ""];
    if (s) add(s, next.apiStatus === "cancelled" || next.apiStatus === "diverted" ? "red" : "green");
  }
  if (Math.abs(depTime(next) - depTime(old)) >= 120_000) add(`Departure now ${fmtTime(depTime(next), next.dep.tz)}${depDelay(next) >= 2 ? ` (${fmtDuration(depDelay(next) * 60_000)} late)` : ""}`, depDelay(next) >= 15 ? "orange" : "green");
  if (Math.abs(arrTime(next) - arrTime(old)) >= 300_000) add(`Arrival now ${fmtTime(arrTime(next), next.arr.tz)}${arrDelay(next) >= 2 ? ` (${fmtDuration(arrDelay(next) * 60_000)} late)` : ""}`, arrDelay(next) >= 15 ? "orange" : "green");
  const field = (k: "depGate" | "arrGate" | "depTerminal" | "arrTerminal" | "baggage" | "aircraftReg", label: string) => {
    if (next[k] && next[k] !== old[k]) add(old[k] ? `${label} changed from ${old[k]} to ${next[k]}` : `${label} ${next[k]}`, old[k] ? "orange" : "blue");
  };
  field("depTerminal", "Departure terminal"); field("depGate", "Departure gate"); field("arrTerminal", "Arrival terminal");
  field("arrGate", "Arrival gate"); field("baggage", "Baggage belt"); field("aircraftReg", "Aircraft");
  if (Math.abs(next.depSched - old.depSched) >= 300_000) add(`Schedule changed: departs ${fmtTime(next.depSched, next.dep.tz)}, was ${fmtTime(old.depSched, old.dep.tz)}`, "orange");
  if (old.aircraftModel && next.aircraftModel && old.aircraftModel !== next.aircraftModel) add(`Aircraft changed to ${next.aircraftModel}`, "orange");
  return out;
}

/** Browser notification while the page is open, when the user has allowed them. */
export function notify(title: string, body: string) {
  try { if (typeof Notification !== "undefined" && Notification.permission === "granted") new Notification(title, { body }); } catch { /* not supported here */ }
}

const REMINDED = "window-seat:reminded";
/** Reminders at known times (3 hours to go, boarding, time to leave, landing soon) while the page is open. Each is sent once. */
export function remind(flights: Flight[], now = Date.now()) {
  let sent: string[] = [];
  try { sent = JSON.parse(localStorage.getItem(REMINDED) ?? "[]"); } catch { /* start again */ }
  const before = sent.length;
  for (const f of flights) {
    if (f.notify === false || f.source === "demo" || f.apiStatus === "cancelled" || arrTime(f) < now) continue;
    const code = `${f.airline} ${f.number}`, dep = depTime(f), arr = arrTime(f);
    const gate = f.depGate ? ` from gate ${f.depGate}` : "";
    const due: [string, number, string, string][] = [
      ["3h", dep - 180 * 60_000, `${code} departs in 3 hours`, `To ${f.arr.city}${gate} at ${fmtTime(dep, f.dep.tz)}.`],
      ["board", dep - 40 * 60_000, `${code} boarding`, `Boarding should start now${f.depGate ? ` at gate ${f.depGate}` : ""}.`],
      ["land", arr - 30 * 60_000, `${code} landing soon`, `Lands in ${f.arr.city} at ${fmtTime(arr, f.arr.tz)}${f.baggage ? `. Bags on belt ${f.baggage}` : ""}.`],
    ];
    if (!f.checklist?.includes("checkin")) {
      const h = ["EK", "SQ", "CX"].includes(f.airline) ? 48 : 24;
      due.push(["ci", f.depSched - h * 3_600_000, `Check in for ${code}`, `${airlineFor(f.airline).name} check-in usually opens ${h} hours before departure.`]);
    }
    if (f.leave) due.push(["leave", dep - (f.leave.buffer + f.leave.drive) * 60_000, `Leave for ${f.dep.iata} now`, `${fmtDuration(f.leave.drive * 60_000)} drive for ${code}.`]);
    for (const [key, at, title, body] of due) {
      const id = `${f.id}-${key}`;
      // Only within 10 minutes of the time, so opening the page late doesn't send old reminders.
      if (now < at || now - at > 10 * 60_000 || sent.includes(id)) continue;
      notify(title, body);
      sent.push(id);
    }
  }
  if (sent.length !== before) localStorage.setItem(REMINDED, JSON.stringify(sent.slice(-200)));
}

/* ------------------------------------------------------------------ Friends */

/** The friend's flight that matters now: in the air or next, else the latest one. */
export function friendFlight(fr: Friend, now: number): Flight | undefined {
  const active = fr.flights.filter((f) => arrTime(f) > now - 6 * 3_600_000).sort((a, b) => depTime(a) - depTime(b));
  return active[0] ?? [...fr.flights].sort((a, b) => depTime(b) - depTime(a))[0];
}

/* ------------------------------------------------------------------ Share links (no server: the flight travels in the link) */

const b64 = (s: string) => btoa(String.fromCharCode(...new TextEncoder().encode(s))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const unb64 = (s: string) => new TextDecoder().decode(Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0)));

/** A link that shows this flight to anyone. Seat, booking code and notes are never included. */
export function shareLink(f: Flight, name?: string): string {
  const d = { a: f.airline, n: f.number, d: f.dep.iata, r: f.arr.iata, s: [f.depSched, f.arrSched, depTime(f), arrTime(f)].map((t) => Math.round(t / 60_000)), g: [f.depTerminal, f.depGate, f.arrTerminal, f.arrGate, f.baggage], m: f.aircraftModel, t: f.apiStatus, o: f.source, w: name || undefined };
  return `${location.origin}${import.meta.env.BASE_URL}#f=${b64(JSON.stringify(d))}`;
}

export async function readShareLink(hash: string): Promise<{ flight: Flight; name?: string } | null> {
  const m = hash.match(/#f=([\w-]+)/);
  if (!m) return null;
  try {
    const d = JSON.parse(unb64(m[1]));
    await loadAirports();
    const a = airportFor(d.d), b = airportFor(d.r);
    const [ds, as, de, ae] = (d.s as number[]).map((x) => x * 60_000);
    if (!a || !b || ![ds, as, de, ae].every(Number.isFinite)) return null;
    const g = (d.g as (string | null)[]).map((x) => (x ? String(x).slice(0, 8) : undefined));
    const base = buildFlight(String(d.a).slice(0, 3), String(d.n).slice(0, 6), place(a), place(b), ds);
    return {
      name: d.w ? String(d.w).slice(0, 40) : undefined,
      flight: { ...base, arrSched: as, depEst: de, arrEst: ae, depTerminal: g[0], depGate: g[1], arrTerminal: g[2], arrGate: g[3], baggage: g[4], aircraftModel: d.m ? String(d.m).slice(0, 60) : undefined, aircraftReg: undefined, source: d.o === "aerodatabox" || d.o === "aviationstack" ? d.o : "manual" },
    };
  } catch { return null; }
}

/* ------------------------------------------------------------------ Import and export */

function csvRows(text: string): string[][] {
  const rows: string[][] = [];
  let row: string[] = [], cell = "", quoted = false;
  const sep = (text.split("\n")[0].match(/;/g)?.length ?? 0) > (text.split("\n")[0].match(/,/g)?.length ?? 0) ? ";" : ",";
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) { if (c === '"') { if (text[i + 1] === '"') { cell += '"'; i++; } else quoted = false; } else cell += c; }
    else if (c === '"') quoted = true;
    else if (c === sep) { row.push(cell); cell = ""; }
    else if (c === "\n") { row.push(cell.replace(/\r$/, "")); rows.push(row); row = []; cell = ""; }
    else cell += c;
  }
  if (cell || row.length) { row.push(cell); rows.push(row); }
  return rows.filter((r) => r.some((x) => x.trim()));
}

const airportIn = (s?: string): Airport | undefined => {
  if (!s) return undefined;
  for (const m of s.toUpperCase().match(/\b[A-Z]{3}\b/g) ?? []) { const a = airportFor(m); if (a) return a; }
  return undefined;
};
/** "2025-03-01", "01/03/2025" or "1 Mar 2025" -> "2025-03-01". Day first when unclear. */
function isoDay(s: string): string | null {
  const a = s.match(/(\d{4})-(\d{2})-(\d{2})/);
  if (a) return a[0];
  const b = s.match(/(\d{1,2})[/.](\d{1,2})[/.](\d{4})/);
  if (b) { const [d, m] = +b[2] > 12 ? [b[2], b[1]] : [b[1], b[2]]; return `${b[3]}-${m.padStart(2, "0")}-${d.padStart(2, "0")}`; }
  const t = Date.parse(s + " UTC");
  return Number.isNaN(t) ? null : new Date(t).toISOString().slice(0, 10);
}
const clock = (s?: string) => s?.match(/(\d{1,2}):(\d{2})/)?.slice(1, 3).map((x) => x.padStart(2, "0")).join(":");

function manual(code: string, from: Airport, to: Airport, dep: number, arr: number | undefined, extra: Partial<Flight>): Flight {
  const p = parseFlightNumber(code);
  const f = buildFlight(p?.airline ?? "ZZ", p?.number ?? `${from.iata}${to.iata}`, place(from), place(to), dep);
  const end = arr && arr > dep && arr - dep < 30 * 3_600_000 ? arr : f.arrSched;
  return { ...f, id: `manual-${f.id}`, source: "manual", arrSched: end, depEst: dep, arrEst: end, depGate: undefined, arrGate: undefined, depTerminal: undefined, arrTerminal: undefined, baggage: undefined, aircraftModel: undefined, aircraftReg: undefined, ...extra };
}

/** The app's own word for a value from another app ("PREMIUM_ECONOMY", "First", "LEISURE"). Numbers mean nothing without their table. */
const pick = (s: string | undefined, options: string[]): string | undefined => {
  const t = s?.toLowerCase().replace(/_/g, " ");
  if (!t || /^\d+$/.test(t)) return undefined;
  if (t === "leisure" && options.includes("Personal")) return "Personal";
  return options.find((o) => o.toLowerCase() === t) ?? options.find((o) => o.toLowerCase().startsWith(t) || t.startsWith(o.toLowerCase()));
};

/** Flights from a CSV export (Window Seat, Flighty, myFlightradar24 and similar). Columns are matched by name. */
export async function fromCsv(text: string): Promise<{ flights: Flight[]; skipped: number }> {
  await loadAirports();
  const [head, ...rows] = csvRows(text);
  const h = (head ?? []).map((x) => x.toLowerCase().replace(/[^a-z ]/g, " ").replace(/\s+/g, " ").trim());
  const col = (...names: (string | RegExp)[]) => { for (const n of names) { const i = h.findIndex((x) => (typeof n === "string" ? x === n : n.test(x))); if (i >= 0) return i; } return -1; };
  const c = {
    date: col("date", /date|day/), airline: col("airline", /airline/), num: col("flight number", "flight", "flight no", /flight n/), from: col("from", "origin", /^dep.*airport|departure$/), to: col("to", "destination", /^arr.*airport|arrival$/),
    dep: col("gate departure scheduled", "dep time", /dep.*(sched|time)/), arr: col("gate arrival scheduled", "arr time", /arr.*(sched|time)/), depA: col("gate departure actual"), arrA: col("gate arrival actual"),
    type: col("aircraft type name", "aircraft", /aircraft type|equipment/), reg: col("tail number", "registration", /tail|regist/), seat: col("seat", "seat number"), seatType: col("seat type"), cabin: col("cabin class", "flight class", "class"), pnr: col("pnr", "booking code"), notes: col("notes", "note"),
    depT: col("dep terminal", "departure terminal"), depG: col("dep gate", "departure gate"), arrT: col("arr terminal", "arrival terminal"), arrG: col("arr gate", "arrival gate"),
    off: col("canceled", "cancelled"), reason: col("flight reason", "reason"), takeOff: col("take off actual", "takeoff actual"), landing: col("landing actual"),
  };
  const flights: Flight[] = [];
  let skipped = 0;
  for (const r of rows) {
    const v = (i: number) => (i >= 0 ? r[i]?.trim() || undefined : undefined);
    const from = airportIn(v(c.from)), to = airportIn(v(c.to));
    const day = isoDay(v(c.date) ?? v(c.dep) ?? "");
    if (!from || !to || !day || from === to) { skipped++; continue; }
    const at = (s: string | undefined, a: Airport) => { const t = clock(s); return t ? zonedToUtc(isoDay(s!) && /\d{4}/.test(s!) ? isoDay(s!)! : day, t, a.tz) : undefined; };
    const dep = at(v(c.dep), from) ?? zonedToUtc(day, "12:00", from.tz);
    let arr = at(v(c.arr), to);
    if (arr && arr <= dep) arr += 86_400_000;
    const al = v(c.airline)?.match(/\b([A-Z]{3}|[A-Z0-9]{2})\b(?![a-z])/)?.[1] ?? "";
    const num = v(c.num) ?? "";
    const code = /^\d+$/.test(num) ? `${airlineFor(al).iata}${num}` : num.replace(/\s/g, "");
    const reg = v(c.type)?.match(/\(([^)]+)\)/)?.[1];
    const depA = at(v(c.depA), from), arrA = at(v(c.arrA), to);
    flights.push(manual(code, from, to, dep, arr, { aircraftModel: v(c.type)?.replace(/\s*\(.*\)/, ""), aircraftReg: v(c.reg) ?? reg, seat: v(c.seat), seatType: pick(v(c.seatType), ["Aisle", "Middle", "Window", "Pilot", "Captain", "Jumpseat"]), cabin: pick(v(c.cabin), ["Premium Economy", "Economy", "Business", "First Class", "Private"]),
      reason: pick(v(c.reason), ["Personal", "Business Trip", "Crew"]), booking: v(c.pnr), notes: v(c.notes), depTerminal: v(c.depT), depGate: v(c.depG), arrTerminal: v(c.arrT), arrGate: v(c.arrG),
      takeOff: at(v(c.takeOff), from), landing: at(v(c.landing), to), ...(/^(true|yes|1)$/i.test(v(c.off) ?? "") ? { apiStatus: "cancelled" as const } : {}), ...(depA ? { depEst: depA, depActual: depA } : {}), ...(arrA ? { arrEst: arrA, arrActual: arrA } : {}) }));
  }
  return { flights, skipped };
}

/** Flights from a calendar file: events that mention a flight number. */
export async function fromIcs(text: string): Promise<{ flights: Flight[]; skipped: number }> {
  await loadAirports();
  const flights: Flight[] = [];
  let skipped = 0;
  for (const ev of text.replace(/\r?\n[ \t]/g, "").split("BEGIN:VEVENT").slice(1)) {
    const get = (k: string) => ev.match(new RegExp(`^${k}[^:\\n]*:(.*)$`, "m"))?.[1]?.replace(/\\[nN]/g, " ").replace(/\\(.)/g, "$1").trim() ?? "";
    const words = `${get("SUMMARY")} ${get("DESCRIPTION")} ${get("LOCATION")}`;
    const code = [...words.matchAll(/\b([A-Z][A-Z0-9]|[0-9][A-Z])\s?(\d{1,4})\b/g)].map((m) => m[1] + m[2]).find((x) => { const p = parseFlightNumber(x); return p && airlineFor(p.airline).icao.length === 3; });
    const start = get("DTSTART");
    const t = start.match(/(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2}))?/);
    if (!code || !t) continue;
    const p = parseFlightNumber(code)!;
    const codes = (words.match(/\b[A-Z]{3}\b/g) ?? []).map((x) => airportFor(x)).filter((x): x is Airport => !!x);
    let [from, to] = codes;
    if (!from || !to || from === to) [from, to] = await knownRoute(p.airline, p.number);
    if (!from || !to) { skipped++; continue; }
    const day = `${t[1]}-${t[2]}-${t[3]}`, hm = t[4] ? `${t[4]}:${t[5]}` : "12:00";
    flights.push(manual(code, from, to, start.endsWith("Z") ? Date.parse(`${day}T${hm}:00Z`) : zonedToUtc(day, hm, from.tz), undefined, {}));
  }
  return { flights, skipped };
}

export function toCsv(flights: Flight[]): string {
  const q = (s?: string) => (s && /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s ?? "");
  const local = (t: number, tz: string) => new Intl.DateTimeFormat("sv-SE", { timeZone: tz, dateStyle: "short", timeStyle: "short" }).format(t);
  const head = "Date,Airline,Flight,From,To,Gate Departure (Scheduled),Gate Departure (Actual),Gate Arrival (Scheduled),Gate Arrival (Actual),Aircraft Type Name,Tail Number,PNR,Seat,Seat Type,Cabin Class,Notes";
  return [head, ...[...flights].sort((a, b) => depTime(a) - depTime(b)).map((f) => [
    local(f.depSched, f.dep.tz).slice(0, 10), f.airline, f.number, f.dep.iata, f.arr.iata, local(f.depSched, f.dep.tz), local(depTime(f), f.dep.tz), local(f.arrSched, f.arr.tz), local(arrTime(f), f.arr.tz),
    f.aircraftModel, f.aircraftReg, f.booking, f.seat, f.seatType, f.cabin, f.notes].map(q).join(","))].join("\n");
}

/* ------------------------------------------------------------------ Time to Leave */

/** Drive time in minutes from here to the airport (OSRM, free, without live traffic). */
export async function driveMinutes(to: { lat: number; lon: number }): Promise<number> {
  const pos = await new Promise<GeolocationPosition>((ok, no) => navigator.geolocation.getCurrentPosition(ok, () => no(new Error("Allow location to plan the drive.")), { timeout: 12_000, maximumAge: 300_000 }));
  const r = await fetch(`https://router.project-osrm.org/route/v1/driving/${pos.coords.longitude.toFixed(3)},${pos.coords.latitude.toFixed(3)};${to.lon},${to.lat}?overview=false`).catch(() => null);
  const s = r?.ok ? (await r.json()).routes?.[0]?.duration : undefined;
  if (!s) throw new Error("No driving route to this airport from here.");
  return Math.ceil(s / 60);
}
