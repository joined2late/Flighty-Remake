import { useEffect, useRef, useState, type ReactNode } from "react";
import type { Flight, Friend } from "../lib/types";
import { arrivalForecast, canSpendOnExtras, forecastKey, isReal, keptDelay, NoKeyError, type Forecast } from "../lib/api";
import { recentDelay, type Board, type Delay } from "../lib/board";
import { arrDelay, arrTime, depTime, fmtDate, fmtDistance, fmtDuration, fmtTime, phase, toneColor } from "../lib/flight";
import { driveMinutes, fromCsv, fromIcs, shareLink, toCsv } from "../lib/more";
import { actions, useAppState } from "../lib/store";
import { airlineFor } from "../data/airlines";
import { IconTile } from "./Parts";
import { Card, FlightCard, Sheet, useChrome } from "../components/UI";
import { AircraftArt } from "../components/AircraftArt";
import { MapView } from "../components/MapView";
import { ageText, aircraftYears, automaticAge, delayOutlook, knownAircraft, lookupAircraft, needsAge, outlookTone, outlookWord, weatherAtHour, type AircraftInfo, type HourWeather } from "../lib/outlook";
import { Close, Icon, Share } from "../components/Icons";

const COLORS = ["#30D158", "#64D2FF", "#FF9F0A", "#BF5AF2", "#FF375F", "#5E5CE6"];
export const initials = (n: string) => n.split(/\s+/).map((w) => w[0]).join("").slice(0, 2).toUpperCase();
const myTz = () => Intl.DateTimeFormat().resolvedOptions().timeZone;

/** A button that runs one lookup and shows why it failed, if it did. */
export function Lookup<T>({ label, run, onDone }: { label: string; run: () => Promise<T>; onDone: (v: T) => void }) {
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<Error | null>(null);
  const c = useChrome();
  return (
    <>
      <button className="bigbtn" style={{ height: 46, fontSize: 16, marginTop: 12 }} disabled={busy} onClick={async () => {
        if (err instanceof NoKeyError) return c.openSettings();
        setBusy(true); setErr(null);
        try { onDone(await run()); } catch (e) { setErr(e as Error); } finally { setBusy(false); }
      }}>{busy ? "Loading…" : err instanceof NoKeyError ? "Add a Free Key" : label}</button>
      {err && <div className="sec" style={{ fontSize: 13, marginTop: 8, color: "var(--red)" }}>{err.message}</div>}
    </>
  );
}

const BUCKET = ["#1e9e48", "#34c759", "#ffcc00", "#ff9500", "#ff3b30"];

/** Arrival Forecast: how this flight number did over the last 90 days. */
export function ForecastCard({ f }: { f: Flight }) {
  const [v, setV] = useState<Forecast | null | undefined>(() => keptDelay<Forecast>(forecastKey(f), 72) ?? undefined);
  useEffect(() => {
    // Loads by itself for flights still to come, while there is plenty left for tracking.
    if (v !== undefined || !isReal(f) || !canSpendOnExtras(6)) return;
    let gone = false;
    arrivalForecast(f).then((x) => { if (!gone) setV(x); }).catch(() => { /* the button stays */ });
    return () => { gone = true; };
  }, [f.id]);
  const late = v ? v.buckets.slice(2).reduce((a, b) => a + b[1], 0) : 0;
  return (
    <Card style={{ marginTop: 18 }}>
      <div className="ctitle">Arrival Forecast</div>
      <div className="csub">{f.airline} {f.number} over the last 90 days</div>
      {v === undefined && <Lookup label="Show Forecast" run={() => arrivalForecast(f)} onDone={setV} />}
      {v === null && <div className="sec" style={{ marginTop: 12 }}>Not enough recent flights to make a forecast.</div>}
      {v && (
        <>
          <div className="kv3" style={{ marginTop: 14 }}>
            <div><span>Late</span><b>{late}%</b></div>
            <div><span>Median</span><b>{Math.abs(v.median) < 2 ? "On time" : `${Math.abs(v.median)}m ${v.median > 0 ? "late" : "early"}`}</b></div>
            <div><span>Observed</span><b>{v.flights} flights</b></div>
          </div>
          <div className="bars">{v.buckets.map(([l, p], i) => [<span key={l}>{l}</span>, <span className="tr" key={l + "b"}><i style={{ width: `${p}%`, background: BUCKET[i] }} /></span>, <span className="pc" key={l + "p"}>{p}%</span>])}</div>
        </>
      )}
    </Card>
  );
}

/** Real delays at an airport over two hours, from its listing. */
export function AirportDelayCard({ iata, board, tz }: { iata: string; board: Board; tz?: string }) {
  const dep = recentDelay(board, board.departures), arr = recentDelay(board, board.arrivals);
  const side = (l: string, d: Delay) => (
    <div className="kv3" style={{ marginTop: 10, alignItems: "end" }}>
      <div><span>{l}</span><b style={{ color: toneColor[d.tone] }}>{d.word}</b></div>
      <div><span>Typical delay</span><b>{d.median}m</b></div>
      <div><span>Cancelled</span><b>{Math.round((d.cancelled / d.total) * 100)}%</b></div>
    </div>
  );
  return (
    <Card>
      <div className="cardt">{iata} delays, 2 hours to {fmtTime(board.at, tz ?? Intl.DateTimeFormat().resolvedOptions().timeZone)}</div>
      {dep && side("Departures", dep)}{arr && side("Arrivals", arr)}
      {!dep && !arr && <div className="sec" style={{ marginTop: 8 }}>Too few flights reported a time.</div>}
    </Card>
  );
}

/** Everything that changed on this flight since it was added. */
export function UpdatesCard({ f }: { f: Flight }) {
  const list = [...(f.updates ?? [])].reverse();
  const [all, setAll] = useState(false);
  return (
    <Card style={{ marginTop: 18 }}>
      <div className="ctitle">Updates</div>
      <div className="csub">{list.length ? `${list.length} update${list.length > 1 ? "s" : ""} for this flight` : "Gate, time and status changes appear here"}</div>
      {list.slice(0, all ? 40 : 4).map((u, i) => (
        <div key={i} style={{ display: "flex", gap: 12, marginTop: 14, fontSize: 16 }}>
          <span style={{ width: 10, height: 10, borderRadius: 5, background: toneColor[u.tone], marginTop: 6, flex: "none" }} />
          <span style={{ flex: 1 }}>{u.text}</span>
          <span className="sec" style={{ fontSize: 14 }}>{fmtDate(u.at, myTz(), { day: "numeric", month: "short" })}, {fmtTime(u.at, myTz())}</span>
        </div>
      ))}
      {list.length > 4 && <button className="morelink" onClick={() => setAll(!all)}>{all ? "Show Less" : "Show More"}</button>}
    </Card>
  );
}

export const canPlanLeave = (f: Flight, now: number) => ["scheduled", "boarding"].includes(phase(f, now)) && depTime(f) - now < 72 * 3_600_000;

/** Time to Leave: drive time plus the time the user wants at the airport. */
export function LeaveCard({ f, now }: { f: Flight; now: number }) {
  const [err, setErr] = useState("");
  const [busy, setBusy] = useState(false);
  const buffer = f.leave?.buffer ?? (f.dep.tz.split("/")[0] === f.arr.tz.split("/")[0] ? 90 : 180);
  const save = (b: number, drive: number) => actions.updateFlight(f.id, { leave: { buffer: b, drive } });
  const at = f.leave ? depTime(f) - (f.leave.buffer + f.leave.drive) * 60_000 : 0;
  return (
    <Card style={{ marginTop: 18 }}>
      <div className="gk">
        <IconTile name="car" color="#0a84ff" />
        <div>
          <b>{f.leave ? `Leave by ${fmtTime(at, f.dep.tz)}` : "Time to Leave"}</b>
          <span>{f.leave ? `${at > now ? `In ${fmtDuration(at - now)}` : "Leave now"} • ${fmtDuration(f.leave.drive * 60_000)} drive to ${f.dep.iata}` : `Plan the drive to ${f.dep.iata}`}</span>
        </div>
      </div>
      {f.leave && <div className="optchips">{[60, 90, 120, 180].map((b) => <button key={b} className={buffer === b ? "on" : ""} onClick={() => save(b, f.leave!.drive)}>{fmtDuration(b * 60_000).replace(" 0m", "")}</button>)}</div>}
      <button className="morelink" disabled={busy} onClick={async () => {
        setBusy(true); setErr("");
        try { save(buffer, await driveMinutes(f.dep)); } catch (e) { setErr((e as Error).message); } finally { setBusy(false); }
      }}>{busy ? "Finding the route…" : f.leave ? "Update Drive Time" : "Plan from My Location"}</button>
      <div className="sec" style={{ fontSize: 13, marginTop: 6, color: err ? "var(--red)" : undefined }}>{err || `${f.leave ? "The buttons set how early you want to be at the airport. " : ""}Your rough location goes to OSRM, a free route service. Traffic isn't included.`}</div>
    </Card>
  );
}

/* ------------------------------------------------------------------ Friends */

const NameField = ({ value, set, hint }: { value: string; set: (s: string) => void; hint: string }) => (
  <div className="bfield" style={{ margin: "14px 0 12px" }}><Icon name="person" size={20} color="var(--sec)" /><input style={{ textTransform: "none" }} value={value} onChange={(e) => set(e.target.value)} placeholder={hint} /></div>
);

/** Whose flight is this? An existing friend or a new one. */
export function ChooseFriend({ f, onClose, onDone }: { f: Flight; onClose: () => void; onDone: () => void }) {
  const { friends } = useAppState();
  const [name, setName] = useState("");
  return (
    <Sheet title="Whose flight?" subtitle={`${f.airline} ${f.number} ${f.dep.city} to ${f.arr.city}`} onClose={onClose} className="half small">
      {friends.map((x) => (
        <button key={x.id} className="arow" onClick={() => { actions.addFriendFlight(x.id, f); onDone(); }}>
          <span className="avatar-lead" style={{ width: 36, height: 36, fontSize: 14, background: x.color }}>{initials(x.name)}</span><span className="t"><b>{x.name}</b></span>
        </button>
      ))}
      <NameField value={name} set={setName} hint="New friend's name" />
      <button className="bigbtn" disabled={!name.trim()} onClick={() => { actions.addFriend({ id: "f" + Date.now(), name: name.trim(), color: COLORS[friends.length % 6], flights: [f] }); onDone(); }}>Add Friend</button>
    </Sheet>
  );
}

export function EditFriend({ fr, onClose }: { fr: Friend; onClose: () => void }) {
  const [name, setName] = useState(fr.name);
  const [color, setColor] = useState(fr.color);
  return (
    <Sheet title="Edit Friend" onClose={onClose} className="half small">
      <div style={{ display: "grid", placeItems: "center", margin: "4px 0 10px" }}><span className="avatar-lead" style={{ width: 84, height: 84, fontSize: 30, background: color }}>{initials(name || "?")}</span></div>
      <NameField value={name} set={setName} hint="Name" />
      <div style={{ display: "flex", justifyContent: "space-between", margin: "18px 4px" }}>{COLORS.map((c) => <button key={c} aria-label={`Colour ${c}`} onClick={() => setColor(c)} style={{ width: 40, height: 40, borderRadius: 20, background: c, boxShadow: c === color ? "0 0 0 3px var(--sheet), 0 0 0 6px var(--blue)" : "none" }} />)}</div>
      <button className="bigbtn" disabled={!name.trim()} onClick={() => { actions.updateFriend(fr.id, { name: name.trim(), color }); onClose(); }}>Save</button>
      <button className="bigbtn" style={{ marginTop: 10, background: "var(--field)", color: "var(--red)" }} onClick={() => { actions.removeFriend(fr.id); onClose(); }}>Remove Friend</button>
    </Sheet>
  );
}

/** A flight opened from a shared link. */
export function SharedFlight({ f, name, now, onClose, onFriend, onMine }: { f: Flight; name?: string; now: number; onClose: () => void; onFriend: () => void; onMine: () => void }) {
  return (
    <Sheet title={name ? `${name}'s flight` : "Shared flight"} subtitle={`${airlineFor(f.airline).name} ${f.number} • ${fmtDate(f.depSched, f.dep.tz)}`} onClose={onClose} className="half small">
      <div className="wmp" style={{ margin: "4px 0 10px", padding: "12px 6px" }}><AircraftArt model={f.aircraftModel} airline={f.airline} tail={airlineFor(f.airline).color} width={340} /></div>
      <FlightCard f={f} now={now} divider={false} />
      <button className="bigbtn" onClick={onFriend}>Add to Friends</button>
      <button className="bigbtn" style={{ marginTop: 10, background: "var(--field)", color: "var(--label)" }} onClick={onMine}>Add to My Flights</button>
      {/iPhone|iPad/.test(navigator.userAgent) && <a className="morelink" style={{ display: "block", textAlign: "center" }} href={shareLink(f, name).replace(/^.*#/, "windowseat://open#")}>Open in the iPhone App</a>}
      <div className="sec" style={{ fontSize: 13, marginTop: 10, textAlign: "center" }}>Times are from when the link was made.</div>
    </Sheet>
  );
}

/* ------------------------------------------------------------------ Import */

export function ImportFlights({ toast, exporting = true }: { toast: (m: string) => void; exporting?: boolean }) {
  const { flights } = useAppState();
  const input = useRef<HTMLInputElement>(null);
  const read = async (file?: File) => {
    if (!file) return;
    const bytes = new Uint8Array(await file.arrayBuffer());
    // Excel also saves UTF-16.
    const text = new TextDecoder(bytes[0] === 0xff && bytes[1] === 0xfe ? "utf-16le" : bytes[0] === 0xfe && bytes[1] === 0xff ? "utf-16be" : "utf-8").decode(bytes);
    const r = /BEGIN:VCALENDAR/.test(text) ? await fromIcs(text) : await fromCsv(text);
    const n = actions.importFlights(r.flights);
    toast(r.flights.length ? `${n} flight${n === 1 ? "" : "s"} imported${r.flights.length - n ? `, ${r.flights.length - n} already here` : ""}${r.skipped ? `, ${r.skipped} skipped (no known airports or date)` : ""}` : r.skipped ? `No flights could be read. ${r.skipped} rows had no known airports or date.` : "No flights found in this file");
    if (input.current) input.current.value = "";
  };
  return (
    <>
      <span className="sec">Pick a CSV file (Flighty, myFlightradar24 or Window Seat export) or a calendar .ics file. It is read in this browser and never uploaded. Flighty: open Settings, then Export Data.</span>
      <input ref={input} type="file" accept=".csv,.ics,text/csv,text/calendar" style={{ display: "none" }} onChange={(e) => read(e.target.files?.[0])} />
      <div className="optchips">
        <button onClick={() => input.current?.click()}><Icon name="download" size={17} /> Choose File</button>
        {exporting && <button disabled={!flights.length} onClick={() => {
          const a = document.createElement("a");
          a.href = URL.createObjectURL(new Blob([toCsv(flights)], { type: "text/csv" }));
          a.download = "window-seat-flights.csv";
          a.click();
          URL.revokeObjectURL(a.href);
        }}>Export CSV</button>}
      </div>
    </>
  );
}

/* ------------------------------------------------------------------ Year in Review */

export function YearReview({ year, flights, units, onClose }: { year: number; flights: Flight[]; units: "km" | "mi"; onClose: () => void }) {
  const [i, setI] = useState(0);
  const c = useChrome();
  const km = flights.reduce((a, f) => a + (f.distanceKm ?? 0), 0);
  const ms = flights.reduce((a, f) => a + arrTime(f) - depTime(f), 0);
  const top = (key: (f: Flight) => string[]) => {
    const m = new Map<string, number>();
    flights.forEach((f) => key(f).forEach((k) => k && m.set(k, (m.get(k) ?? 0) + 1)));
    return [...m.entries()].sort((a, b) => b[1] - a[1]);
  };
  const airports = top((f) => [f.dep.iata, f.arr.iata]), airlines = top((f) => [f.airline]), types = top((f) => [f.aircraftModel ?? ""]);
  const cities = new Map(flights.flatMap((f) => [[f.dep.iata, f.dep.city], [f.arr.iata, f.arr.city]] as [string, string][]));
  const long = [...flights].sort((a, b) => (b.distanceKm ?? 0) - (a.distanceKm ?? 0))[0];
  const late = [...flights].sort((a, b) => arrDelay(b) - arrDelay(a))[0];
  const month = top((f) => [fmtDate(f.depSched, f.dep.tz, { month: "long" })])[0];
  const al = airlineFor(airlines[0]?.[0]);
  const typeAl = airlineFor(flights.find((f) => f.aircraftModel === types[0]?.[0])?.airline);
  const n = (k: number, w: string) => `${k} ${w}${k === 1 ? "" : "s"}`;
  const big = (v: string, l: string, sub?: ReactNode) => <><div className="yv">{v}</div><div className="yl">{l}</div>{sub && <div className="ys">{sub}</div>}</>;
  const pages: [string, ReactNode][] = [
    ["#1d1f6b, #3b1a8c", big(String(year), "Your year in the air", `${n(flights.length, "flight")} through ${n(airports.length, "airport")}`)],
    ["#200a5e, #5b2ce0", <><div style={{ height: 300, borderRadius: 20, overflow: "hidden", position: "relative", marginBottom: 24 }}><MapView flights={flights} now={0} bottomInset={20} style="history" theme="light" look="passport" /></div>{big(fmtDistance(km, units), "flown", `${(km / 40075).toFixed(1)} times around the Earth`)}</>],
    ["#00466b, #0a84ff", big(fmtDuration(ms), "in the air", month && `Busiest month: ${month[0]}, ${n(month[1], "flight")}`)],
    ["#064d3b, #12a37a", <>{big(al.name, "Most flown airline", n(airlines[0]?.[1] ?? 0, "flight"))}{types[0] && <div style={{ marginTop: 34 }}><AircraftArt model={types[0][0]} airline={typeAl.iata} tail={typeAl.color} width={360} /><div className="ys">Most flown aircraft: {types[0][0]}</div></div>}</>],
    ["#7a3b00, #ff9f0a", big(cities.get(airports[0]?.[0]) ?? "", "Most visited airport", `${airports[0]?.[0]}, ${n(airports[0]?.[1] ?? 0, "flight")}`)],
  ];
  if (long) pages.push(["#4a0d4f, #bf5af2", big(`${long.dep.iata} to ${long.arr.iata}`, "Longest flight", `${long.airline} ${long.number}, ${fmtDistance(long.distanceKm ?? 0, units)} in ${fmtDuration(arrTime(long) - depTime(long))}`)]);
  if (late && arrDelay(late) >= 15) pages.push(["#3d120d, #c62828", big(fmtDuration(arrDelay(late) * 60_000), "Longest delay", `${late.airline} ${late.number}, ${late.dep.city} to ${late.arr.city}`)]);
  return (
    <div className="review" style={{ background: `linear-gradient(160deg, ${pages[i][0]})` }} onClick={(e) => {
      const r = e.currentTarget.getBoundingClientRect();
      if (e.clientX - r.left < r.width / 3) setI(Math.max(0, i - 1));
      else if (i < pages.length - 1) setI(i + 1);
      else onClose();
    }}>
      <div className="dash">{pages.map((_, k) => <i key={k} className={k <= i ? "on" : ""} />)}</div>
      <div className="rtop"><span>{year} Year in Review</span><button aria-label="Close" onClick={(e) => { e.stopPropagation(); onClose(); }}><Close size={16} color="#fff" /></button></div>
      <div className="rbody" key={i}>{pages[i][1]}</div>
      <button className="rshare" onClick={(e) => { e.stopPropagation(); c.share(`My ${year} in the air: ${n(flights.length, "flight")}, ${fmtDistance(km, units)}, ${fmtDuration(ms)}, ${n(airports.length, "airport")}.`); }}><Share size={18} color="#fff" /> Share</button>
    </div>
  );
}

/** Delay Outlook: each real signal with its source, and the likelihood they add up to. No guessed minutes. */
export function OutlookCard({ f, now }: { f: Flight; now: number }) {
  const [w, setW] = useState<[HourWeather | null, HourWeather | null]>([null, null]);
  useEffect(() => {
    let gone = false;
    Promise.all([weatherAtHour(f.dep, depTime(f)), weatherAtHour(f.arr, arrTime(f))]).then((x) => { if (!gone) setW(x); });
    return () => { gone = true; };
  }, [f.id]);
  const fs = delayOutlook(f, w[0], w[1], now), tone = outlookTone(fs);
  return (
    <Card style={{ marginTop: 18 }}>
      <div style={{ display: "flex", alignItems: "baseline" }}>
        <div className="ctitle" style={{ flex: 1 }}>Delay Outlook</div>
        <b style={{ color: tone ? toneColor[tone] : "var(--sub)", fontWeight: 800 }}>{outlookWord(tone)}</b>
      </div>
      <div className="sec">Likelihood of a delay, from the signals below</div>
      {!fs.length && <div className="sec" style={{ marginTop: 10 }}>Nothing to go on yet. The inbound plane, airport delays and weather are checked closer to departure.</div>}
      {fs.map((x) => (
        <div key={x.title + x.detail} style={{ display: "flex", gap: 12, marginTop: 12 }}>
          <i style={{ width: 10, height: 10, borderRadius: 5, background: toneColor[x.tone], marginTop: 6, flex: "none" }} />
          <div>
            <b style={{ fontSize: 16 }}>{x.title}</b>
            <div style={{ fontSize: 15 }}>{x.detail}</div>
            <div className="sec" style={{ fontSize: 12 }}>{x.source}</div>
          </div>
        </div>
      ))}
      <div className="sec" style={{ fontSize: 12, marginTop: 12, opacity: 0.8 }}>Window Seat doesn't guess minutes. The airline's own times always come first.</div>
    </Card>
  );
}

/** "Registration VH-XZB · 7.2 years old", looking the plane up once while plenty is left. */
export function AgeLine({ reg }: { reg?: string }) {
  const [info, setInfo] = useState<AircraftInfo | null>(() => knownAircraft(reg));
  useEffect(() => {
    setInfo(knownAircraft(reg));
    if (!needsAge(reg)) return;
    let gone = false;
    automaticAge(reg).then((x) => { if (!gone) setInfo(x); });
    return () => { gone = true; };
  }, [reg]);
  const age = ageText(info);
  return <div className="reg">{reg ? `Registration ${reg}${age ? ` · ${age}` : ""}` : "Registration not known yet"}</div>;
}

/** Aircraft Stats: ages of the planes flown. */
export function AgesSection({ regs }: { regs: string[] }) {
  const [, setTick] = useState(0);
  const [busy, setBusy] = useState(false);
  const [note, setNote] = useState("");
  const known = regs.map((r) => [r, knownAircraft(r)] as const).map(([r, i]) => [r, i ? aircraftYears(i) : null] as const).filter((x): x is readonly [string, number] => x[1] != null);
  const missing = regs.filter((r) => needsAge(r));
  const run = async () => {
    setBusy(true);
    try {
      for (const r of missing) {
        if (!canSpendOnExtras(1)) { setNote("Stopped to keep lookups for your flights."); break; }
        await lookupAircraft(r);
        setTick((t) => t + 1);
      }
    } catch (e) { setNote(e instanceof Error ? e.message : "Couldn't look up every plane."); }
    setBusy(false);
  };
  const sorted = [...known].sort((a, b) => a[1] - b[1]);
  const mid = sorted.length ? sorted[Math.floor(sorted.length / 2)][1] : 0;
  const decades = new Map<number, number>();
  sorted.forEach(([r, y]) => { const i = knownAircraft(r); const built = i?.firstFlight ?? i?.delivery ?? Date.now() - y * 365.25 * 86_400_000; const d = Math.floor(new Date(built).getUTCFullYear() / 10) * 10; decades.set(d, (decades.get(d) ?? 0) + 1); });
  const most = Math.max(1, ...decades.values());
  return (
    <div className="sec2">
      <div className="hd"><h3>Aircraft Age</h3></div>
      {!sorted.length && <div className="sec" style={{ marginTop: 8 }}>No ages yet</div>}
      {sorted.length > 0 && <>
        <div style={{ display: "flex", alignItems: "baseline", gap: 6, marginTop: 6 }}><span style={{ fontSize: 44 }}>{mid.toFixed(1)}</span><span className="sec" style={{ fontSize: 17 }}>years, median age</span></div>
        {[...decades.keys()].sort((a, b) => b - a).map((d) => <div key={d} className="tybar"><span>{d}s</span><div><i style={{ width: `${Math.max(3, (decades.get(d)! / most) * 100)}%` }} /></div><em>{decades.get(d)}</em></div>)}
        <div className="kv3" style={{ marginTop: 12 }}>
          <div><span>Newest</span><b>{sorted[0][0]} · {sorted[0][1].toFixed(1)} yrs</b></div>
          <div><span>Oldest</span><b>{sorted[sorted.length - 1][0]} · {sorted[sorted.length - 1][1].toFixed(1)} yrs</b></div>
        </div>
        <div className="sec" style={{ fontSize: 13, marginTop: 6 }}>{sorted.length} of {regs.length} planes known</div>
      </>}
      {missing.length > 0 && <button className="bigbtn" disabled={busy} onClick={run} style={{ height: 46, fontSize: 16, marginTop: 12 }}>{busy ? "Looking up…" : `Look Up ${missing.length} Plane${missing.length === 1 ? "" : "s"}`}</button>}
      {note && <div className="sec" style={{ fontSize: 13, marginTop: 6 }}>{note}</div>}
      <div className="sec" style={{ fontSize: 12, marginTop: 8, opacity: 0.8 }}>Each plane is looked up once, from its first flight date (AeroDataBox).</div>
    </div>
  );
}
