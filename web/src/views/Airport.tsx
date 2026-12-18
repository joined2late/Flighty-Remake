import { useEffect, useRef, useState, type ReactNode } from "react";
import type { Flight, Place } from "../lib/types";
import { isActive, actions, useAppState } from "../lib/store";
import { arrTime, depTime, delayTone, fmtDuration, fmtTime, phase, toneColor } from "../lib/flight";
import { automaticBoard, boardLate, boardTime, HOURS_AHEAD, HOURS_BACK, loadBoard, savedBoard, score, type Board, type BoardFlight, type Score } from "../lib/board";
import { appleMapsAirport, appleMapsDirections } from "../lib/appleMaps";
import { airlineFor } from "../data/airlines";
import { airportFor } from "../data/airports";
import { terminalShort } from "../lib/extras";
import { weatherAge, weatherAt, weatherColor, weatherIcon, weatherText, type Weather } from "../lib/weather";
import { Card, FlightCard, Sheet } from "../components/UI";
import { AirlineBadge } from "../components/AirlineBadge";
import { Icon, Share } from "../components/Icons";
import { AirportDelayCard, Lookup } from "./More";
import { CountryDot } from "./Search";
import { getKey } from "../lib/api";

const countryName = (code: string) => { try { return new Intl.DisplayNames(["en-AU"], { type: "region" }).of(code) ?? code; } catch { return code; } };
const count = (keys: string[]): [string, number][] => {
  const n = new Map<string, number>();
  keys.forEach((k) => n.set(k, (n.get(k) ?? 0) + 1));
  return [...n].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
};
const pct = (n: number, total: number) => Math.round((n / Math.max(1, total)) * 100);
const share = (text: string) => { if (navigator.share) navigator.share({ text }).catch(() => {}); else navigator.clipboard?.writeText(text); };

/** Any airport: how it is running, weather, punctuality, busiest airlines and routes, then the boards from the bottom bar. */
export function AirportCard({ ap, now, onClose }: { ap: Place; now: number; onClose: () => void }) {
  const { flights, friends, settings } = useAppState();
  const [w, setW] = useState<Weather | null>(null);
  const [board, setBoard] = useState<Board | null>(() => savedBoard(ap.iata));
  const [none, setNone] = useState(false);
  const [side, setSide] = useState<null | "departures" | "arrivals">(null);
  const [menu, setMenu] = useState(false);
  const [looking, setLooking] = useState(!board && !!getKey("aerodatabox"));
  useEffect(() => { weatherAt(ap.lat, ap.lon).then(setW); }, [ap.iata]);
  useEffect(() => { if (getKey("aerodatabox")) automaticBoard(ap).then((b) => { if (b) setBoard(b); }).finally(() => setLooking(false)); }, [ap.iata]);
  const at = (f: Flight) => f.dep.iata === ap.iata || f.arr.iata === ap.iata;
  const here = [...flights, ...friends.flatMap((f) => f.flights)].filter((f) => at(f) && isActive(f, now)).sort((a, b) => depTime(a) - depTime(b));
  const visits = (list: Flight[]) => list.filter((f) => at(f) && phase(f, now) === "landed" && arrTime(f) <= now).length;
  const regulars = [{ name: settings.name || "You", color: "#0A84FF", n: visits(flights) }, ...friends.map((f) => ({ name: f.name, color: f.color, n: visits(f.flights) }))].filter((x) => x.n).sort((a, b) => b.n - a.n).slice(0, 3);
  const on = !!settings.favourites?.includes(ap.iata);
  const country = airportFor(ap.iata)?.country;

  if (side) return <BoardSheet ap={ap} now={now} departing={side === "departures"} board={board} setBoard={setBoard} onSwap={() => setSide(side === "departures" ? "arrivals" : "departures")} onClose={() => setSide(null)} />;
  return (
    <Sheet title={ap.name} subtitle={<span className="apchips"><i>{ap.iata}</i><i>{fmtTime(now, ap.tz)} local</i>{country && <><CountryDot country={country} size={18} />{ap.city}, {countryName(country)}</>}</span>} onClose={onClose} className="half small airport">
      <div className="stack">
        {board && <AirportDelayCard iata={ap.iata} board={board} tz={ap.tz} />}
        {board ? <><Punctuality title="Departure Performance" s={score(board, board.departures)} /><Punctuality title="Arrival Performance" s={score(board, board.arrivals)} /></> : (
          <Card>
            <div className="cardt">Departures, arrivals and airport stats</div>
            {none ? <div className="sec" style={{ marginTop: 8 }}>No flights listed for this airport right now.</div>
              : looking ? <div className="sec" style={{ marginTop: 10 }}>Loading…</div> : <Lookup label="Load Airport" run={() => loadBoard(ap)} onDone={(b) => { setBoard(b); setNone(!b); }} />}
          </Card>
        )}
        {w && <Card><div className="apweather"><div><span>Current Weather</span><b>{settings.units === "mi" ? `${Math.round(w.temp * 9 / 5 + 32)}°F` : `${Math.round(w.temp)}°C`}</b><span>{weatherText(w.code)}{weatherAge(w)}</span></div><Icon name={weatherIcon(w)} size={52} color={weatherColor(w)} strokeWidth={1.6} /></div></Card>}
        {board && <Figures board={board} />}
        {here.length > 0 && <Card><div className="cardt">Your flights here</div><div className="list flush">{here.map((f, i) => <FlightCard key={f.id} f={f} now={now} divider={i < here.length - 1} />)}</div></Card>}
        {regulars.length > 0 && (
          <Card>
            <div className="cardt">Runway Regulars</div>
            {regulars.map((r, i) => <div key={i} className="regular"><em>{i + 1}</em><i style={{ background: r.color }}>{r.name[0].toUpperCase()}</i><b>{r.name}</b><span>{r.n} flight{r.n === 1 ? "" : "s"}</span></div>)}
          </Card>
        )}
        <div className="sec" style={{ fontSize: 13 }}>Airport figures come from AeroDataBox.</div>
      </div>
      <div className="apbar">
        <div className="capsule">
          <button onClick={() => setSide("departures")} aria-label="Departures"><Icon name="takeoff" size={22} /></button>
          <button onClick={() => setSide("arrivals")} aria-label="Arrivals"><Icon name="landing" size={22} /></button>
          <button onClick={() => actions.toggleFavourite(ap.iata)} aria-pressed={on} aria-label={on ? "Remove from favourites" : "Add to favourites"}><span style={{ fontSize: 22, color: on ? "#f5b400" : undefined }}>{on ? "★" : "☆"}</span></button>
          <button onClick={() => setMenu(!menu)} aria-label="More"><Icon name="dots" size={22} /></button>
        </div>
        <button className="blue" aria-label="Share" onClick={() => share(`${ap.name} (${ap.iata}), ${fmtTime(now, ap.tz)} local time${w ? `, ${Math.round(w.temp)}°C` : ""}`)}><Share size={19} color="#fff" /></button>
        {menu && (
          <div className="menu" style={{ left: 60, bottom: 62 }} onClick={() => setMenu(false)}>
            <a href={appleMapsDirections(ap)} target="_blank" rel="noreferrer"><Icon name="route" size={20} /> Directions</a>
            <a href={`https://duckduckgo.com/?q=${encodeURIComponent(`${ap.name} airport ${ap.iata} official site`)}`} target="_blank" rel="noreferrer"><Icon name="globe" size={20} /> Airport Website</a>
            <a href={appleMapsAirport(ap)} target="_blank" rel="noreferrer"><Icon name="map" size={20} /> Open in Apple Maps</a>
          </div>
        )}
      </div>
    </Sheet>
  );
}

function Punctuality({ title, s }: { title: string; s: Score }) {
  const cell = (l: string, n: number, c: string) => <div><span>{l}</span><b style={{ color: n ? c : undefined }}>{pct(n, s.total)}%</b><i>{n}</i></div>;
  return (
    <Card>
      <div className="cardt">{title}</div>
      <div className="sec" style={{ fontSize: 13 }}>{s.total ? `Last ${HOURS_BACK} hours, ${s.total} flights with a reported time` : "No times reported yet"}</div>
      {s.total > 0 && <>
        <div className="kv3 perf">{cell("On Time", s.onTime, "var(--gtext)")}{cell("Delayed 15m+", s.late, "var(--red)")}{cell("Cancelled", s.cancelled, "var(--label)")}</div>
        <div className="scorebar">{([[s.onTime, "var(--green)"], [s.late, "var(--red)"], [s.cancelled, "var(--sec)"]] as [number, string][]).map(([n, c], i) => n > 0 && <i key={i} style={{ flex: n, background: c }} />)}</div>
      </>}
    </Card>
  );
}

/** Counts, busiest airlines, the most disrupted ones and busiest routes in the loaded listing. */
function Figures({ board }: { board: Board }) {
  const [dep, setDep] = useState(true);
  const [more, setMore] = useState(false);
  const list = dep ? board.departures : board.arrivals;
  const airlines = count(list.map((f) => f.airline)), routes = count(list.map((f) => f.iata).filter(Boolean)), top = airlines.slice(0, 5);
  const reported = list.filter((f) => f.cancelled || f.revised !== undefined), bad = reported.filter((f) => f.cancelled || boardLate(f) >= 15);
  const worst = count(bad.map((f) => f.airline)).slice(0, 5);
  return (
    <Card>
      <div style={{ fontSize: 20, fontWeight: 700 }}>Airport Stats</div>
      <div className="sec" style={{ fontSize: 13 }}>{HOURS_BACK} hours back to {HOURS_AHEAD} ahead, loaded {fmtTime(board.at, Intl.DateTimeFormat().resolvedOptions().timeZone)}</div>
      <div className="seg7"><button className={dep ? "on" : ""} onClick={() => setDep(true)}>Departures</button><button className={dep ? "" : "on"} onClick={() => setDep(false)}>Arrivals</button></div>
      <div className="kv3" style={{ gridTemplateColumns: "repeat(4,1fr)" }}>
        {([["Flights", list.length], ["Airlines", airlines.length], ["Airports", routes.length], ["Countries", new Set(routes.map(([c]) => airportFor(c)?.country).filter(Boolean)).size]] as [string, number][]).map(([l, n]) => <div key={l}><span>{l}</span><b>{n}</b></div>)}
      </div>
      <h4>Busiest Airlines</h4>
      <div className="scorebar tall">{top.map(([a, n], i) => <i key={a} style={{ flex: n, background: "var(--blue)", opacity: 1 - i * 0.17 }} />)}<i style={{ flex: Math.max(0.01, list.length - top.reduce((a, b) => a + b[1], 0)), background: "var(--blue)", opacity: 0.12 }} /></div>
      <div className="apshare">{top.map(([a, n]) => <span key={a}><AirlineBadge code={a} size={26} />{pct(n, list.length)}%</span>)}</div>
      {worst.length > 0 && <>
        <h4>Most Disrupted Airlines</h4>
        {worst.map(([a, n]) => <div key={a} className="apbad"><AirlineBadge code={a} size={22} /><div><i style={{ width: `${(n / worst[0][1]) * 100}%` }} /></div><span>{n} of {reported.filter((f) => f.airline === a).length}</span></div>)}
        <div className="sec" style={{ fontSize: 13 }}>Cancelled or 15 minutes late or more</div>
      </>}
      <h4>Busiest Routes</h4>
      {routes.slice(0, more ? 15 : 5).map(([c, n]) => <div key={c} className="aproute"><b>{c}</b><span>{list.find((f) => f.iata === c)?.city}</span><i>{n} FLIGHT{n === 1 ? "" : "S"}</i></div>)}
      {routes.length > 5 && <button className="linkbtn" onClick={() => setMore(!more)}>{more ? "Show Less" : "Show More"}</button>}
    </Card>
  );
}

/** Departures or arrivals with filters and a line at the current time. */
function BoardSheet({ ap, now, departing, board, setBoard, onSwap, onClose }: {
  ap: Place; now: number; departing: boolean; board: Board | null; setBoard: (b: Board) => void; onSwap: () => void; onClose: () => void;
}) {
  const [city, setCity] = useState("");
  const [airline, setAirline] = useState("");
  const [none, setNone] = useState(false);
  const line = useRef<HTMLDivElement>(null);
  const all = board ? (departing ? board.departures : board.arrivals) : [];
  const rows = all.filter((f) => (!city || f.city === city) && (!airline || f.airline === airline));
  const next = rows.find((f) => boardTime(f) > now && !f.done)?.id;
  useEffect(() => { line.current?.scrollIntoView({ block: "center" }); }, [departing, !board]);
  const names = [...new Map(all.map((f) => [f.airline, f.airlineName]))].sort((a, b) => a[1].localeCompare(b[1]));
  const pick = (label: string, v: string, set: (s: string) => void, opts: [string, string][]): ReactNode => (
    <label className={v ? "on" : ""}>{opts.find(([k]) => k === v)?.[1] ?? label}<select value={v} aria-label={label} onChange={(e) => set(e.target.value)}><option value="">All</option>{opts.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></label>
  );
  return (
    <Sheet title={`${ap.iata} ${departing ? "Departures" : "Arrivals"}`} onClose={onClose} className="half small board-sheet">
      <div className="bchips">
        <button onClick={() => { setCity(""); setAirline(""); onSwap(); }}><Icon name={departing ? "landing" : "takeoff"} size={16} /> {departing ? "Arrivals" : "Departures"}</button>
        {pick(departing ? "To" : "From", city, setCity, [...new Set(all.map((f) => f.city))].sort().map((c) => [c, c]))}
        {pick("Airlines", airline, setAirline, names)}
      </div>
      {!board && <Card><div className="cardt">{ap.name}, {HOURS_BACK} hours back to {HOURS_AHEAD} ahead</div>{none ? <div className="sec">No flights listed for this airport right now.</div> : <Lookup label="Load Flights" run={() => loadBoard(ap)} onDone={(b) => { if (b) setBoard(b); else setNone(true); }} />}</Card>}
      {board && !rows.length && <div className="sec" style={{ padding: "18px 0" }}>No flights match.</div>}
      {rows.map((f) => (
        <div key={f.id}>
          {f.id === next && <div className="nowline" ref={line}><span>{fmtTime(now, ap.tz)} LOCAL TIME</span><i /><span>NOW</span></div>}
          <BoardRow f={f} tz={ap.tz} departing={departing} />
        </div>
      ))}
      {board && <div style={{ paddingTop: 16 }}><div className="sec" style={{ fontSize: 13 }}>Loaded {fmtDuration(now - board.at)} ago. Flight data: AeroDataBox.</div><Lookup label="Load Again" run={() => loadBoard(ap)} onDone={(b) => b && setBoard(b)} /></div>}
    </Sheet>
  );
}

function BoardRow({ f, tz, departing }: { f: BoardFlight; tz: string; departing: boolean }) {
  const m = boardLate(f), late = !f.cancelled && m >= 15;
  const [word, color] = f.cancelled ? ["Cancelled", "var(--red)"] : late ? [`${fmtDuration(m * 60_000)} Late`, toneColor[delayTone(m)]] : f.done ? [departing ? "Departed" : "Landed", "var(--gtext)"]
    : f.revised === undefined ? ["Scheduled", "var(--sec)"] : m <= -5 ? [`${fmtDuration(-m * 60_000)} Early`, "var(--gtext)"] : ["On Time", "var(--gtext)"];
  const spot = f.gate ? `Gate ${f.gate}` : f.belt ? `Belt ${f.belt}` : f.terminal ? terminalShort(f.terminal) : "";
  return (
    <div className={`brow ${f.done ? "done" : ""} ${f.cancelled ? "off" : ""}`}>
      <div className="tm"><b style={{ color: late ? color : undefined }}>{fmtTime(boardTime(f), tz)}</b>{late && <s>{fmtTime(f.sched, tz)}</s>}</div>
      <div className="to"><b>{f.city}</b><span style={{ color }}><i style={{ background: color }} />{word}</span></div>
      <div className="fl"><b><AirlineBadge code={airlineFor(f.airline).iata} size={16} /> {f.code}</b><span>{spot}</span></div>
    </div>
  );
}
