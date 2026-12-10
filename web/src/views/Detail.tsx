import { useEffect, useState, type ReactNode } from "react";
import type { Flight, Settings } from "../lib/types";
import {
  arrDelay, arrTime, delayTone, depDelay, depTime, fmtDate, fmtDistance, fmtDuration, fmtTime, phase, toneColor,
  fmtAgo,
} from "../lib/flight";
import { connections, demoInbound, groupTrips } from "../lib/extras";
import { findInbound, isReal, SOURCES, type LiveSource } from "../lib/api";
import { appleMapsAirport, appleMapsDirections } from "../lib/appleMaps";
import { AirportDelayCard, canPlanLeave, ForecastCard, LeaveCard, UpdatesCard } from "./More";
import { shareLink } from "../lib/more";
import { localDate } from "../lib/demo";
import { actions, refreshNow, useAppState } from "../lib/store";
import { AirlineBadge } from "../components/AirlineBadge";
import { Card, DirDot, RoundButton, Scaffold, Sheet } from "../components/UI";
import { AircraftArt } from "../components/AircraftArt";
import { airlineFor } from "../data/airlines";
import { Chevron, Close, Icon, Share } from "../components/Icons";

interface Weather { temp: number; code: number; day: boolean; at: number }

const WEATHER = "window-seat:weather";
const HOUR = 3_600_000;
/** Weather is kept for a day, so it can still be shown (with its age) without a connection. */
const savedWeather = (): Record<string, Weather> => {
  try { return JSON.parse(localStorage.getItem(WEATHER) ?? "{}"); } catch { return {}; }
};
async function weatherAt(lat: number, lon: number): Promise<Weather | null> {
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
const weatherAge = (w: Weather) => (Date.now() - w.at > HOUR ? ` • ${fmtAgo(Date.now() - w.at)}` : "");
const weatherIcon = (w: Weather) => (w.code <= 1 ? (w.day ? "sun" : "moon") : w.code <= 2 ? "cloudSun" : w.code === 3 ? "cloud" : w.code <= 48 ? "fog" : w.code <= 67 ? "rain" : w.code <= 77 ? "snow" : w.code <= 82 ? "rain" : "storm");
const weatherText = (c: number) => (c === 0 ? "clear" : c === 1 ? "mostly clear" : c === 2 ? "few clouds" : c === 3 ? "overcast" : c <= 48 ? "fog" : c <= 67 ? "rain" : c <= 77 ? "snow" : c <= 82 ? "showers" : "thunderstorms");
const weatherColor = (w: Weather) => (w.code <= 2 ? "#ffb300" : w.code === 3 || w.code <= 48 ? "#8e8e93" : "#3d8bfd");

const cleanCode = (s: string) => s.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 12);

/** Hours between two zones at a moment, e.g. -3. */
function tzDiff(f: Flight): number {
  const off = (tz: string, t: number) => {
    const s = new Intl.DateTimeFormat("en-US", { timeZone: tz, timeZoneName: "longOffset" }).format(t);
    const m = s.match(/GMT([+-])(\d{2}):?(\d{2})?/);
    return m ? (m[1] === "-" ? -1 : 1) * (+m[2] + +(m[3] ?? 0) / 60) : 0;
  };
  return off(f.arr.tz, arrTime(f)) - off(f.dep.tz, depTime(f));
}

const dayKey = (t: number, tz: string) => new Intl.DateTimeFormat("en-CA", { timeZone: tz }).format(t);

/** Flight page: header, status box, times, booking and seat, Good to Know, plane, timetable, airline, history, notes. */
export function Detail({ f, now, settings, theme, readOnly, onBack, onDelete, toast, onAlternates, onFriend }: {
  f: Flight; now: number; settings: Settings; theme: "light" | "dark"; readOnly?: boolean;
  onBack: () => void; onDelete: () => void; onExpand?: () => void; toast: (m: string) => void;
  onAlternates: (from: string, to: string, date: string) => void; onFriend: (f: Flight) => void;
}) {
  const { flights } = useAppState();
  const [wDep, setWDep] = useState<Weather | null>(null);
  const [wArr, setWArr] = useState<Weather | null>(null);
  const [wLoaded, setWLoaded] = useState(false);
  const [inbound, setInbound] = useState<Flight | null>(null);
  const [ap, setAp] = useState<Flight["dep"] | null>(null);
  const [menu, setMenu] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [booking, setBooking] = useState(false);
  const [sharing, setSharing] = useState(false);
  const [timetable, setTimetable] = useState(() => localStorage.getItem("window-seat:timetable") === "open");
  const toggleTimetable = () => setTimetable((v) => { localStorage.setItem("window-seat:timetable", v ? "closed" : "open"); return !v; });
  useEffect(() => {
    weatherAt(f.dep.lat, f.dep.lon).then(setWDep);
    weatherAt(f.arr.lat, f.arr.lon).then(setWArr).finally(() => setWLoaded(true));
  }, [f.id]);
  useEffect(() => {
    let gone = false;
    setInbound(f.source === "demo" ? demoInbound(f) : null);
    if (isReal(f)) findInbound(f).then((x) => { if (!gone) setInbound(x); }).catch(() => { /* optional detail */ });
    return () => { gone = true; };
  }, [f.id, f.aircraftReg]);
  const refresh = async () => {
    toast("Updating…");
    try { toast((await refreshNow(f.id, true)) ? "Flight updated" : "No newer data for this flight"); }
    catch (e) { toast((e as Error).message); }
  };

  const p = phase(f, now);
  const units = settings.units;
  const km = f.distanceKm ?? 0;
  const total = arrTime(f) - depTime(f);
  const temp = (w: Weather) => (units === "mi" ? `${Math.round(w.temp * 9 / 5 + 32)}°F` : `${Math.round(w.temp)}°C`);
  const airline = airlineFor(f.airline);
  const overnight = dayKey(arrTime(f), f.arr.tz) !== dayKey(depTime(f), f.dep.tz);

  // Status box
  const status = (() => {
    const g = (s: string) => <b style={{ display: "inline", color: "var(--gtext)" }}>{s}</b>;
    const late = (m: number) => (m >= 2 ? `${fmtDuration(m * 60_000)} Late` : m <= -2 ? `${fmtDuration(-m * 60_000)} Early` : "On Time");
    const tone = p === "cancelled" || p === "diverted" ? "red" : delayTone(p === "landed" || p === "enroute" || p === "departed" ? arrDelay(f) : depDelay(f));
    const color = (s: string) => <b style={{ display: "inline", color: tone === "green" ? "var(--gtext)" : toneColor[tone] }}>{s}</b>;
    switch (p) {
      case "cancelled": return { tone, title: <>Cancelled</>, l2: "Contact the airline to rebook." };
      case "diverted": return { tone, title: <>Diverted</>, l2: "Waiting for an update." };
      case "landed": return { tone, title: <>Arrived {color(late(arrDelay(f)))}</>, l2: `Total ${fmtDuration(total)} • ${fmtDistance(km, units)}` };
      case "enroute":
      case "departed": return { tone, title: <>Landing in {color(fmtDuration(arrTime(f) - now))}</>, l2: `Arrives at gate ${late(arrDelay(f)).toLowerCase()}` };
      case "boarding": return { tone, title: <>Boarding {f.depGate ? <>at Gate {g(f.depGate)}</> : "now"}</>, l2: `Gate Departure in ${fmtDuration(Math.max(0, depTime(f) - now))}` };
      default: return {
        tone,
        title: <>Gate Departure in {color(fmtDuration(depTime(f) - now))}</>,
        l2: depDelay(f) >= 15 ? `Departs ${fmtDuration(depDelay(f) * 60_000)} late` : f.depGate ? `Departs from Gate ${f.depGate}` : "Gate not announced yet",
      };
    }
  })();

  const block = (arriving: boolean) => {
    const pl = arriving ? f.arr : f.dep;
    const time = arriving ? arrTime(f) : depTime(f);
    const sched = arriving ? f.arrSched : f.depSched;
    const delay = arriving ? arrDelay(f) : depDelay(f);
    const bad = p === "cancelled";
    // Any lateness shows red on the big time (as in the reference); early and on time show green.
    const tc = bad || delay >= 2 ? "var(--red)" : "var(--gtext)";
    const word = bad ? "Cancelled" : delay <= -2 ? `${fmtDuration(-delay * 60_000)} Early` : delay < 2 ? "On Time" : `${fmtDuration(delay * 60_000)} Late`;
    const left = time - now;
    const count = left > 0 ? `${arriving ? "Arrives" : "Departs"} in ${fmtDuration(left)}` : `${fmtDuration(-left)} ago`;
    const plus = arriving && overnight ? "+1" : "";
    const gate = arriving ? f.arrGate : f.depGate;
    const term = arriving ? f.arrTerminal : f.depTerminal;
    return (
      <div className="tb">
        <button className="ap" onClick={() => setAp(pl)}>
          <DirDot dir={arriving ? "down" : "up"} color="var(--label)" size={17} />
          <b>{pl.iata}</b> • {pl.name} <span className="sec">›</span>
        </button>
        <div className="row2">
          <div style={{ minWidth: 0 }}>
            <div>
              <span className="t num" style={{ color: tc }}>{fmtTime(time, pl.tz)}{plus && <sup>{plus}</sup>}</span>
              {Math.abs(delay) >= 2 && <span className="was">{fmtTime(sched, pl.tz)}</span>}
            </div>
            <div className="sub"><b style={{ color: tc }}>{word}</b> • {count}</div>
          </div>
          <div className="pills">
            <div style={{ display: "flex", gap: 6 }}>
              {arriving && f.baggage && <span className="yp"><Icon name="bag" size={18} strokeWidth={2.4} />{f.baggage}</span>}
              <span className="yp"><span style={{ display: "grid", transform: arriving ? "rotate(90deg)" : undefined }}><Icon name="external" size={16} strokeWidth={3} /></span>{gate ?? "--"}</span>
            </div>
            <div className="term">{term ? <>Terminal <b>{/^\d+$/.test(term) ? `T${term}` : term}</b></> : ""}</div>
          </div>
        </div>
      </div>
    );
  };

  const plainText = [
    `${airline.name} ${f.number} on ${fmtDate(f.depSched, f.dep.tz, { day: "numeric", month: "short", year: "numeric" })}`,
    "",
    `${f.dep.city} to ${f.arr.city}`,
    `↗ ${fmtTime(depTime(f), f.dep.tz)} ${f.dep.iata}`,
    `(${depDelay(f) >= 2 ? `${fmtDuration(depDelay(f) * 60_000)} late` : "On Time"})`,
    `↘ ${fmtTime(arrTime(f), f.arr.tz)} ${f.arr.iata}`,
    `(${arrDelay(f) >= 2 ? `${fmtDuration(arrDelay(f) * 60_000)} late` : "On Time"})`,
    "",
    `Flight length ${fmtDuration(total)}.`,
    "",
    `Departing ${f.depTerminal ? `Terminal ${f.depTerminal} • ` : ""}Gate ${f.depGate ?? "--"}`,
    `Arriving ${f.arrTerminal ? `Terminal ${f.arrTerminal} • ` : ""}Gate ${f.arrGate ?? "--"}`,
  ].join("\n");

  const doShare = async (text: string) => {
    try {
      if (navigator.share) await navigator.share({ title: `${f.airline} ${f.number}`, text });
      else { await navigator.clipboard.writeText(text); toast("Copied"); }
    } catch { /* dismissed */ }
  };

  // Connection into or out of this flight (from the user's own flights).
  const trip = groupTrips(flights.filter((x) => Math.abs(depTime(x) - depTime(f)) < 2 * 86_400_000)).find((t) => t.flights.some((x) => x.id === f.id));
  const conn = trip ? connections(trip).find((c) => c.inbound.id === f.id) : undefined;
  const route = flights.filter((x) => x.id !== f.id && x.dep.iata === f.dep.iata && x.arr.iata === f.arr.iata && arrTime(x) < now).sort((a, b) => depTime(b) - depTime(a));
  const routeKm = route.reduce((a, x) => a + (x.distanceKm ?? 0), 0);
  const routeMs = route.reduce((a, x) => a + arrTime(x) - depTime(x), 0);
  const diff = tzDiff(f);

  const header = (
    <div className="dhead">
      <AirlineBadge code={f.airline} size={38} />
      <div className="grow">
        <div className="caps">{f.airline} {f.number} • {fmtDate(f.depSched, f.dep.tz, { weekday: "short", day: "numeric", month: "short" })}</div>
        <div className="ttl">{f.dep.city} to {f.arr.city}</div>
      </div>
      <RoundButton label="Close" onClick={onBack}><Close size={15} color="currentColor" /></RoundButton>
    </div>
  );

  const footer = (
    <div className="dfoot">
      <button className="more" onClick={() => setMenu(true)} aria-label="More"><Icon name="dots" size={24} /></button>
      <button className="share" onClick={() => setSharing(true)}><Share size={19} color="#fff" /> Share</button>
    </div>
  );

  const apCard = (pl: Flight["dep"], w: Weather | null, arriving: boolean) => (
    <>
      <Card onClick={() => setAp(pl)}>
        <div className="aprow"><span className="dot" style={{ background: toneColor[delayTone(arriving ? arrDelay(f) : depDelay(f))] }} /><b style={{ fontWeight: 500 }}>{pl.iata}</b> <span className="sec">›</span>
          <span className="r">{delayTone(arriving ? arrDelay(f) : depDelay(f)) === "green" ? "Normal Operations" : "Delays on this flight"}</span></div>
      </Card>
      <Card>
        <div className="gk">
          <span className="ic">{w ? <Icon name={weatherIcon(w)} size={28} color={weatherColor(w)} strokeWidth={2} /> : <Icon name="cloud" size={28} color="var(--ter)" />}</span>
          <div><b>{arriving ? "Arrival" : "Departure"} Weather</b><span>{w ? `${temp(w)} and ${weatherText(w.code)}${weatherAge(w)}` : wLoaded ? "Not available offline" : "Loading…"}</span></div>
        </div>
      </Card>
    </>
  );

  return (
    <>
      <Scaffold flights={[f]} now={now} theme={theme} selectedId={f.id} onFit pinned={header} footer={footer}>
        <div className={`sbox ${status.tone === "red" ? "red" : status.tone === "orange" ? "orange" : ""}`}>
          <b>{status.title}</b>
          <div className="l2">{status.l2}</div>
        </div>
        {block(false)}
        <div className="dmid"><Icon name="clock" size={15} /> {fmtDuration(total)} • {fmtDistance(km, units)}{overnight && <> • <Icon name="moon" size={14} /> Overnight</>}<span className="rule" /></div>
        {block(true)}

        {!readOnly && (
          <div className="cards2">
            <Card className="hc" onClick={() => setBooking(true)}>
              <div className="top"><Icon name="ticket" size={26} />
                {f.booking
                  ? <span className="capbtn" onClick={(e) => { e.stopPropagation(); navigator.clipboard?.writeText(f.booking!); toast("Booking code copied"); }}>COPY</span>
                  : <span className="capbtn" onClick={async (e) => {
                    e.stopPropagation();
                    try { const t = cleanCode(await navigator.clipboard.readText()); if (t) actions.updateFlight(f.id, { booking: t }); else toast("Clipboard has no booking code"); }
                    catch { toast("Clipboard not available"); }
                  }}>PASTE</span>}
              </div>
              <div>{f.booking ? <><b style={{ fontFamily: "ui-monospace, Menlo, monospace" }}>{f.booking}</b><span>Booking Code</span></> : <><b>Booking Code</b><span>Tap to Edit</span></>}</div>
            </Card>
            <Card className="hc" onClick={() => setBooking(true)}>
              <div className="top"><Icon name="seat" size={26} />{f.seatType && <span className="sec" style={{ fontSize: 13 }}>{f.seatType}</span>}</div>
              <div>{f.seat ? <><b>Seat {f.seat}</b><span>{f.cabin ?? "Economy"}</span></> : <><b>Seat</b><span>Tap to Edit</span></>}</div>
            </Card>
          </div>
        )}

        {!readOnly && canPlanLeave(f, now) && <LeaveCard f={f} now={now} />}

        <div className="h2">Good to Know</div>
        <div className="stack">
          {apCard(f.dep, wDep, false)}
          {apCard(f.arr, wArr, true)}
          {conn && (
            <Card>
              <div style={{ display: "flex", justifyContent: "space-between", fontSize: 18 }}><span>Connection Assistant</span><b style={{ color: toneColor[conn.tone], fontWeight: 600 }}>{conn.tone === "red" ? "At Risk" : conn.tone === "orange" ? "Tight" : "Relaxed"}</b></div>
              <div className="sec" style={{ fontSize: 16, marginTop: 6 }}>{fmtDuration(conn.time)} at {conn.airport.iata} before {conn.outbound.airline} {conn.outbound.number} to {conn.outbound.arr.city}. Typical transit needs {conn.inbound.dep.tz.split("/")[0] === conn.outbound.arr.tz.split("/")[0] ? "40m" : "1h 15m"}.</div>
            </Card>
          )}
          {diff !== 0 && (
            <Card>
              <div className="gk">
                <span className="ic"><Icon name="history" size={26} /></span>
                <div><b>{diff > 0 ? "+" : "-"}{Math.abs(diff)} Hours Timezone Change</b>
                  <span>{fmtTime(arrTime(f), f.arr.tz)} arrival is {fmtTime(arrTime(f), f.dep.tz)} {f.dep.city} time</span></div>
              </div>
            </Card>
          )}
        </div>

        {f.source !== "demo" && phase(f, now) !== "landed" && <ForecastCard f={f} />}

        <div className="wmp" style={{ marginTop: 18 }}>
          <div className="hd"><b>Where's My Plane?</b><span>{f.aircraftModel ?? "Aircraft not assigned yet"}</span></div>
          <div className="art"><AircraftArt model={f.aircraftModel} tail={airline.color} airline={f.airline} width={330} /></div>
          <div className="body">
            <div className="reg">{f.aircraftReg ? `Registration ${f.aircraftReg}` : "Registration not known yet"}</div>
            <div className="inleg">
              <Icon name="takeoff" size={18} />
              <span>This Flight</span>
              <span className="r" style={{ color: toneColor[delayTone(depDelay(f))] }}>{depDelay(f) >= 2 ? `${fmtDuration(depDelay(f) * 60_000)} late` : "On Time"}</span>
            </div>
            {inbound && (
              <div className="inleg" style={{ background: "none", padding: "8px 12px 0" }}>
                <Icon name="landing" size={18} color="var(--sec)" />
                <span><span className="sec">Inbound </span>{inbound.dep.city} to {inbound.arr.city}</span>
                <span className="r sec">{arrTime(inbound) > now ? `Lands in ${fmtDuration(arrTime(inbound) - now)}` : "Arrived"}</span>
              </div>
            )}
          </div>
        </div>

        <Card style={{ marginTop: 18 }}>
          <button onClick={toggleTimetable} aria-expanded={timetable} style={{ display: "flex", alignItems: "center", width: "100%", textAlign: "left" }}>
            <span style={{ flex: 1 }}><span className="ctitle" style={{ display: "block" }}>Detailed Timetable</span><span className="csub" style={{ display: "block" }}>Scheduled, Estimated, Predicted and Actual</span></span>
            <span style={{ display: "grid", color: "var(--ter)", transition: "transform .25s", transform: timetable ? "rotate(-90deg)" : "rotate(90deg)" }}><Chevron size={15} /></span>
          </button>
          {timetable && <><div className="tt">
            {(() => {
              const row = (k: string, s: number | string, e: number | string, tz: string, good: boolean, actual = false) => (
                <>
                  <div className="k">{k}</div>
                  <div className="v"><span>Scheduled</span>{typeof s === "number" ? fmtTime(s, tz) : s}</div>
                  <div className="v"><span>{actual ? "Actual" : "Estimated"}</span><b style={{ fontWeight: 400, color: good ? "var(--gtext)" : "var(--orange)" }}>{typeof e === "number" ? fmtTime(e, tz) : e}</b></div>
                </>
              );
              const predicted = (t: number | undefined, tz: string, known: boolean) => t !== undefined && !known && <><div className="k" /><div className="v" /><div className="v"><span>Predicted</span>{fmtTime(t, tz)}</div></>;
              const taxiOut = 15 * 60_000, taxiIn = 8 * 60_000;
              const off = f.takeOff ?? depTime(f) + taxiOut, down = f.landing ?? arrTime(f) - taxiIn;
              return (
                <>
                  <div className="cap first">DEPART</div>
                  {row("Gate Departure", f.depSched, depTime(f), f.dep.tz, depDelay(f) < 15, !!f.depActual)}
                  {predicted(f.depPredicted, f.dep.tz, !!f.depActual)}
                  {row("Take Off", f.depSched + taxiOut, off, f.dep.tz, depDelay(f) < 15, !!f.takeOff)}
                  <div className="cap">ARRIVE</div>
                  {row("Landing", f.arrSched - taxiIn, down, f.arr.tz, arrDelay(f) < 15, !!f.landing)}
                  {row("Gate Arrival", f.arrSched, arrTime(f), f.arr.tz, arrDelay(f) < 15, !!f.arrActual)}
                  {predicted(f.arrPredicted, f.arr.tz, !!f.arrActual)}
                  <div className="cap">TOTALS</div>
                  {row("Air Time", fmtDuration(f.arrSched - f.depSched - taxiOut - taxiIn), fmtDuration(down - off), f.arr.tz, true, !!f.takeOff && !!f.landing)}
                  {row("Total Time", fmtDuration(f.arrSched - f.depSched), fmtDuration(total), f.arr.tz, arrDelay(f) < 15, !!f.arrActual)}
                </>
              );
            })()}
          </div>
          {!(f.takeOff && f.landing) && <div className="sec" style={{ fontSize: 13, marginTop: 12 }}>Estimated take off and landing use typical taxi times.</div>}</>}
        </Card>

        <Card style={{ marginTop: 18 }}>
          <div style={{ display: "flex", gap: 12, alignItems: "center" }}>
            <AirlineBadge code={f.airline} size={40} />
            <div><div className="ctitle" style={{ fontSize: 22 }}>{airline.name}</div></div>
          </div>
          <div className="abtns" style={{ flexWrap: "wrap" }}>
            <a style={{ flexBasis: "45%" }} href={`https://duckduckgo.com/?q=${encodeURIComponent(airline.name + " customer service phone number")}`} target="_blank" rel="noreferrer">CONTACT</a>
            <a style={{ flexBasis: "45%" }} href={`https://duckduckgo.com/?q=!ducky+${encodeURIComponent(airline.name + " official site")}`} target="_blank" rel="noreferrer">WEBSITE</a>
            <a style={{ flexBasis: "45%" }} href={`https://x.com/search?q=${encodeURIComponent(airline.name)}`} target="_blank" rel="noreferrer">X / TWITTER</a>
            <a style={{ flexBasis: "45%" }} href={`https://www.facebook.com/search/pages/?q=${encodeURIComponent(airline.name)}`} target="_blank" rel="noreferrer">FACEBOOK</a>
          </div>
          <div className="kv3"><div><span>ICAO</span><b>{airline.icao}</b></div><div><span>IATA</span><b>{airline.iata}</b></div><div><span>Flight</span><b>{f.airline}{f.number}</b></div></div>
        </Card>

        <Card style={{ marginTop: 18 }}>
          <div className="ctitle">My History on This Route</div>
          <div className="csub">{f.dep.iata} → {f.arr.iata}</div>
          <div className="kv3" style={{ marginTop: 14 }}>
            <div><span>Flights</span><b><Icon name="takeoff" size={17} /> {route.length}</b></div>
            <div><span>Distance</span><b><Icon name="compass" size={17} /> {fmtDistance(routeKm, units)}</b></div>
            <div><span>Flight Time</span><b><Icon name="clock" size={17} /> {fmtDuration(routeMs)}</b></div>
          </div>
          {route.length === 0 ? <div className="sec" style={{ fontSize: 16, marginTop: 14 }}>No past flights on this route</div> : (
            <>
              <div className="sec" style={{ fontSize: 16, marginTop: 14 }}>Most recent flights</div>
              {route.slice(0, 3).map((x) => (
                <div key={x.id} style={{ display: "flex", gap: 12, alignItems: "center", marginTop: 12 }}>
                  <AirlineBadge code={x.airline} size={28} />
                  <div style={{ flex: 1 }}><div style={{ fontSize: 18 }}>{fmtDate(x.depSched, x.dep.tz, { day: "numeric", month: "short", year: "numeric" })}</div><div className="sec" style={{ fontSize: 15 }}>{fmtDuration(arrTime(x) - depTime(x))}</div></div>
                  <div style={{ textAlign: "right" }}><div style={{ fontSize: 18 }}>{x.airline} {x.number}</div><div className="sec" style={{ fontSize: 14 }}>{[x.aircraftReg, x.aircraftModel].filter(Boolean).join(" • ")}</div></div>
                </div>
              ))}
            </>
          )}
        </Card>

        {f.source !== "demo" && <UpdatesCard f={f} />}

        {!readOnly && (
          <Card style={{ marginTop: 18 }}>
            <div className="ctitle">Notes</div>
            <textarea className="notes" placeholder="Tap to Edit" defaultValue={f.notes ?? ""} key={f.id} onBlur={(e) => actions.updateFlight(f.id, { notes: e.target.value.trim() || undefined })} />
          </Card>
        )}
        <div className="sec" style={{ fontSize: 13, textAlign: "center", margin: "18px 0 6px" }}>
          {isReal(f) ? `Flight data: ${SOURCES[f.source as LiveSource].name} • Updated ${now - f.updatedAt > 12 * HOUR ? fmtAgo(now - f.updatedAt) : fmtTime(f.updatedAt, Intl.DateTimeFormat().resolvedOptions().timeZone)}`
            : f.source === "manual" ? "Added by hand. This flight doesn't update." : "Sample flight, not real data."}
        </div>
      </Scaffold>

      {menu && (
        <>
          <div className="menu-catch" onClick={() => setMenu(false)} />
          <div className="menu" style={{ left: 66, bottom: 90 }} onClick={() => setMenu(false)}>
            <button onClick={() => { navigator.clipboard?.writeText(`${f.airline}${f.number}`); toast("Flight number copied"); }}><Icon name="copy" size={20} /> Copy Flight Number</button>
            <button onClick={() => onAlternates(f.dep.iata, f.arr.iata, localDate(f.depSched, f.dep.tz))}><Icon name="route" size={20} /> Alternate Flights</button>
            {isReal(f) && <button onClick={refresh}><Icon name="history" size={20} /> Refresh</button>}
            <div className="sep" />
            <a className="mi" href={appleMapsAirport(f.dep)} target="_blank" rel="noreferrer"><Icon name="map" size={20} /> Open {f.dep.iata} In Maps</a>
            <a className="mi" href={appleMapsDirections(f.dep)} target="_blank" rel="noreferrer"><Icon name="car" size={20} /> Directions to {f.dep.iata}</a>
            {!readOnly && (
              <>
                <div className="sep" />
                <button onClick={() => { actions.updateFlight(f.id, { notify: !f.notify }); toast(f.notify ? "Alerts off" : "Alerts on"); }}><Icon name="bell" size={20} /> {f.notify ? "Disable Alerts" : "Enable Alerts"}</button>
                <button onClick={() => { actions.updateFlight(f.id, { liveActivity: f.liveActivity === false }); toast(f.liveActivity === false ? "Live Activity on" : "Live Activity off"); }}><Icon name="bolt" size={20} /> {f.liveActivity === false ? "Enable Live Activities" : "Disable Live Activities"}</button>
                <div className="sep" />
                <button onClick={() => { onFriend(f); }}><Icon name="friendsPlane" size={20} /> Move To Friends</button>
              </>
            )}
            <button className="danger" onClick={() => setConfirmDelete(true)}><Icon name="trash" size={20} /> Delete Flight</button>
          </div>
        </>
      )}

      {confirmDelete && (
        <>
          <div className="menu-catch" onClick={() => setConfirmDelete(false)} />
          <div className="alert">
            <p>Are you sure you want to delete this flight?</p>
            <div className="btns">
              <button onClick={() => setConfirmDelete(false)}>Cancel</button>
              <button className="danger" onClick={() => {
                onDelete();
                onBack(); toast("Flight deleted");
              }}>Delete Flight</button>
            </div>
          </div>
        </>
      )}

      {booking && <BookingDetails f={f} onClose={() => setBooking(false)} toast={toast} />}

      {sharing && <ShareSheet f={f} name={settings.name} text={plainText} onClose={() => setSharing(false)} onShare={doShare} />}

      {ap && (() => {
        const w = ap.iata === f.dep.iata ? wDep : wArr;
        const delay = f.dep.iata === ap.iata ? depDelay(f) : arrDelay(f);
        const tone = delayTone(delay);
        return (
          <Sheet title={ap.name} subtitle={<>{ap.iata} • {ap.city} • {fmtTime(now, ap.tz)} local</>} onClose={() => setAp(null)} className="half small">
            <StarRow iata={ap.iata} />
            <div className="stack">
              <Card><div className="aprow"><span className="dot" style={{ background: toneColor[tone] }} />{tone === "green" ? "Your flight here is on time" : "Your flight here is delayed"}</div></Card>
              {f.source !== "demo" && <AirportDelayCard iata={ap.iata} />}
              {w && <Card><div className="gk"><span className="ic"><Icon name={weatherIcon(w)} size={28} color={weatherColor(w)} strokeWidth={2} /></span><div><b>Weather now</b><span>{temp(w)} and {weatherText(w.code)}{weatherAge(w)}</span></div></div></Card>}
              <a className="card" href={appleMapsAirport(ap)} target="_blank" rel="noreferrer"><div className="gk"><span className="ic"><Icon name="map" size={24} color="var(--blue)" /></span><div><b>Open in Apple Maps</b><span>Terminals, parking and directions</span></div></div></a>
            </div>
            <div className="sec" style={{ fontSize: 13, marginTop: 12 }}>Your status comes from your own flight. Airport delays come from AeroDataBox.</div>
          </Sheet>
        );
      })()}
    </>
  );
}

/** Adds an airport to the favourites in Airports, or removes it. */
function StarRow({ iata }: { iata: string }) {
  const on = !!useAppState().settings.favourites?.includes(iata);
  return <button className="sharechip" style={{ marginBottom: 12 }} aria-pressed={on} onClick={() => actions.toggleFavourite(iata)}><span style={{ color: on ? "#f5b400" : undefined }}>{on ? "★" : "☆"}</span> {on ? "Favourite" : "Add to Favourites"}</button>;
}

/** Any airport: favourite star, delays, weather and Apple Maps. */
export function AirportCard({ ap, now, onClose }: { ap: Flight["dep"]; now: number; onClose: () => void }) {
  const [w, setW] = useState<Weather | null>(null);
  const { units } = useAppState().settings;
  useEffect(() => { weatherAt(ap.lat, ap.lon).then(setW); }, [ap.iata]);
  return (
    <Sheet title={ap.name} subtitle={<>{ap.iata} • {ap.city} • {fmtTime(now, ap.tz)} local</>} onClose={onClose} className="half small">
      <StarRow iata={ap.iata} />
      <div className="stack">
        <AirportDelayCard iata={ap.iata} />
        {w && <Card><div className="gk"><span className="ic"><Icon name={weatherIcon(w)} size={28} color={weatherColor(w)} strokeWidth={2} /></span><div><b>Weather now</b><span>{units === "mi" ? `${Math.round(w.temp * 9 / 5 + 32)}°F` : `${Math.round(w.temp)}°C`} and {weatherText(w.code)}{weatherAge(w)}</span></div></div></Card>}
        <a className="card" href={appleMapsAirport(ap)} target="_blank" rel="noreferrer"><div className="gk"><span className="ic"><Icon name="map" size={24} color="var(--blue)" /></span><div><b>Open in Apple Maps</b><span>Terminals, parking and directions</span></div></div></a>
      </div>
    </Sheet>
  );
}

/** Booking Details: booking code, seat with position chips, class and reason. */
function BookingDetails({ f, onClose, toast }: { f: Flight; onClose: () => void; toast: (m: string) => void }) {
  const [code, setCode] = useState(f.booking ?? "");
  const [seat, setSeat] = useState(f.seat ?? "");
  const [type, setType] = useState(f.seatType);
  const [cabin, setCabin] = useState(f.cabin);
  const [reason, setReason] = useState(f.reason);
  const done = () => {
    actions.updateFlight(f.id, { booking: cleanCode(code) || undefined, seat: seat.trim().toUpperCase() || undefined, seatType: type, cabin, reason });
    onClose();
  };
  const chips = (opts: [string, ReactNode][], v: string | undefined, set: (x: string | undefined) => void) => (
    <div className="optchips">
      {opts.map(([k, icon]) => <button key={k} className={v === k ? "on" : ""} onClick={() => set(v === k ? undefined : k)}>{icon}{k}</button>)}
    </div>
  );
  return (
    <Sheet title="Booking Details" onClose={done} center trailing={<button className="donebtn" onClick={done}>Done</button>}>
      <div className="blabel" style={{ marginTop: 4 }}>Booking Code</div>
      <div className="bfield">
        <Icon name="ticket" size={20} color="var(--sec)" />
        <input value={code} onChange={(e) => setCode(e.target.value)} placeholder="Booking Code" />
        <button className="capbtn" style={{ color: "#fff", background: "var(--sec)" }} onClick={async () => {
          try { const t = cleanCode(await navigator.clipboard.readText()); if (t) setCode(t); } catch { toast("Clipboard not available"); }
        }}>PASTE</button>
      </div>
      <div className="blabel">Seat</div>
      <div className="bfield"><Icon name="seat" size={20} color="var(--sec)" /><input value={seat} onChange={(e) => setSeat(e.target.value)} placeholder="Seat, e.g. 42K" /></div>
      {chips([["Aisle", <Icon name="seat" size={17} />], ["Middle", <Icon name="seat" size={17} />], ["Window", <Icon name="seat" size={17} />], ["Pilot", null], ["Captain", null], ["Jumpseat", null]], type, setType)}
      <div className="blabel">Class</div>
      {chips([["Economy", <span className="lt">E</span>], ["Premium Economy", <span className="lt">E+</span>], ["Business", <span className="lt">B</span>], ["First Class", <span className="lt">F</span>], ["Private", <span className="lt">P</span>]], cabin, setCabin)}
      <div className="blabel">Reason</div>
      {chips([["Personal", null], ["Business Trip", null], ["Crew", null]], reason, setReason)}
    </Sheet>
  );
}

/** Share sheet: swipe between Plain Text, a boarding-pass card and a departures-board card. */
function ShareSheet({ f, name, text, onClose, onShare }: { f: Flight; name?: string; text: string; onClose: () => void; onShare: (t: string) => void }) {
  const [page, setPage] = useState(0);
  const pages = [
    {
      title: "Flight Link", sub: "Opens this flight in any browser", btn: "Share Link",
      node: (
        <div className="wmp" style={{ margin: "10px auto", maxWidth: 330, padding: "14px 6px", textAlign: "left" }}>
          <div className="hd"><b style={{ fontSize: 20 }}>{f.dep.city} to {f.arr.city}</b><span style={{ fontSize: 15 }}>{f.airline} {f.number} • {fmtDate(f.depSched, f.dep.tz)}</span></div>
          <AircraftArt model={f.aircraftModel} airline={f.airline} tail={airlineFor(f.airline).color} width={320} />
        </div>
      ),
    },
    { title: "Plain Text", sub: "Current details and status", btn: "Share Text", node: <div className="plaintext">{text}</div> },
    {
      title: "Boarding Pass", sub: "A pass-style card for your story", btn: "Share",
      node: (
        <div className="pass">
          <div className="top"><b>{airlineFor(f.airline).name.toUpperCase()}</b><span>BOARDING PASS</span></div>
          <div className="route">{f.dep.iata}<br />→{f.arr.iata}</div>
          <div className="meta">DEPARTURE<b>{fmtDate(f.depSched, f.dep.tz, { day: "2-digit", month: "short", year: "2-digit" }).toUpperCase()} {fmtTime(f.depSched, f.dep.tz)}</b><br />SEAT<b>{f.seat ?? "—"}</b></div>
        </div>
      ),
    },
    {
      title: "Flight Status", sub: "Announce your departure or arrival", btn: "Share",
      node: (
        <div className="board2">
          <div className="h">✈ {f.dep.iata} Departures</div>
          <div className="g"><span>TIME</span><span>TO</span><span>FLIGHT</span><span>REMARKS</span>
            <b>{fmtTime(depTime(f), f.dep.tz)}</b><b>{f.arr.city}</b><b>{f.airline} {f.number}</b><b className="st">{depDelay(f) >= 15 ? "DELAYED" : "ON TIME"}</b></div>
        </div>
      ),
    },
  ];
  return (
    <Sheet title="Share" onClose={onClose} className="half small">
      <div className="carousel" onScroll={(e) => { const el = e.target as HTMLDivElement; setPage(Math.round(el.scrollLeft / el.clientWidth)); }}>
        {pages.map((p) => <div key={p.title}><h3>{p.title}</h3><p>{p.sub}</p>{p.node}</div>)}
      </div>
      <div className="dots">{pages.map((_, i) => <i key={i} className={i === page ? "on" : ""} />)}</div>
      <button className="bigbtn" onClick={() => onShare(page === 0 ? `${name ? `${name} is flying` : "Follow"} ${f.airline} ${f.number} ${f.dep.city} to ${f.arr.city}: ${shareLink(f, name)}` : page === 1 ? text : `${f.airline} ${f.number} ${f.dep.city} to ${f.arr.city}, departs ${fmtTime(depTime(f), f.dep.tz)}`)}><Share size={19} color="#fff" /> {pages[page].btn}</button>
    </Sheet>
  );
}
