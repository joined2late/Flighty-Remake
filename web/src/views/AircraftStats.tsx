import { useState } from "react";
import type { Flight } from "../lib/types";
import { arrTime, depTime, fmtDistance, fmtDuration } from "../lib/flight";
import { AircraftArt } from "../components/AircraftArt";
import { AirlineBadge } from "../components/AirlineBadge";
import { ShareChip } from "../components/UI";
import { Close, Share } from "../components/Icons";
import { AgesSection } from "./More";
import { aircraftYears, cleanReg, knownAircraft } from "../lib/outlook";

type Period = "all" | number;
const short = (m: string) => m.replace(/^(Airbus|Boeing|Embraer|Bombardier|De Havilland)\s+/i, "");
const plural = (n: number) => `${n} flight${n === 1 ? "" : "s"}`;
const share = (text: string) => { if (navigator.share) navigator.share({ text }).catch(() => {}); else navigator.clipboard?.writeText(text); };
const group = (list: Flight[], key: (f: Flight) => string | undefined) => {
  const m = new Map<string, Flight[]>();
  list.forEach((f) => { const k = key(f); if (k) m.set(k, [...(m.get(k) ?? []), f]); });
  return [...m].sort((a, b) => b[1].length - a[1].length || a[0].localeCompare(b[0]));
};
const COLORS = ["#0a84ff", "#32ade6", "#af52de", "#ff9500", "#30d158", "#ff375f"];

/** "All Aircraft Stats", worked out from the flight log. Ages are left out: no free source gives them without a lookup per plane. */
export function AircraftStats({ flights, initial, years, units, onClose }: { flights: Flight[]; initial: Period; years: number[]; units: "km" | "mi"; onClose: () => void }) {
  const [period, setPeriod] = useState<Period>(initial);
  const [by, setBy] = useState<"Flights" | "Time" | "Distance">("Flights");
  const list = flights.filter((f) => period === "all" || new Date(f.depSched).getFullYear() === period);
  const known = list.filter((f) => f.aircraftModel);
  const types = group(known, (f) => short(f.aircraftModel!)), makers = group(known, (f) => f.aircraftModel!.split(" ")[0]), tails = group(known, (f) => f.aircraftReg);
  const ms = (fs: Flight[]) => fs.reduce((a, f) => a + Math.max(0, arrTime(f) - depTime(f)), 0), km = (fs: Flight[]) => fs.reduce((a, f) => a + (f.distanceKm ?? 0), 0);
  const value = (fs: Flight[]) => (by === "Flights" ? fs.length : by === "Time" ? ms(fs) : km(fs));
  const label = (fs: Flight[]) => (by === "Flights" ? `${fs.length}` : by === "Time" ? fmtDuration(ms(fs)) : fmtDistance(km(fs), units));
  const sorted = [...types].sort((a, b) => value(b[1]) - value(a[1])).slice(0, 12), most = Math.max(1, ...sorted.map(([, fs]) => value(fs)));
  const cabins = group(list, (f) => f.cabin), seats = group(list, (f) => f.seat), kinds = group(list, (f) => f.seatType), reasons = group(list, (f) => f.reason);
  const n = (g: [string, Flight[]][], k: string) => g.find(([x]) => x === k)?.[1].length ?? 0;
  const top = types[0], repeat = tails.filter(([, fs]) => fs.length > 1).slice(0, 5);
  const text = top ? `${types.length} aircraft types on ${plural(known.length)}. Most flown: ${top[0]}, ${plural(top[1].length)}.` : "Aircraft Stats";
  const fig = (l: string, v: string | number, d?: string) => <div><span>{l}</span><b>{v}</b>{d && <i>{d}</i>}</div>;
  return (
    <div className="fs acstats">
      <div className="sky">
        <div className="bar"><button onClick={onClose} aria-label="Close"><Close size={15} color="currentColor" /></button><h2>Aircraft Stats</h2><button onClick={() => share(text)} aria-label="Share"><Share size={19} color="currentColor" /></button></div>
        <div className="per">{(["all", ...years] as Period[]).map((p) => <button key={p} className={period === p ? "on" : ""} onClick={() => setPeriod(p)}>{p === "all" ? "All-Time" : p}</button>)}</div>
        <div className="figs">{fig("Total Aircraft", tails.length || types.length, makers[0] && `${Math.round((makers[0][1].length / known.length) * 100)}% ${makers[0][0]}`)}{(() => {
          const aged = tails.map(([r, fs]) => { const i = knownAircraft(r); const y = i && aircraftYears(i); return y == null ? null : { y, m: short(fs[0].aircraftModel!) }; }).filter((x): x is { y: number; m: string } => !!x).sort((a, b) => a.y - b.y);
          const n = aged[0], o = aged[aged.length - 1];
          return <>{fig("Newest Aircraft", n ? `${n.y.toFixed(1)} yrs` : "–", n ? n.m : "No ages yet")}{fig("Oldest Aircraft", o ? `${o.y.toFixed(1)} yrs` : "–", o ? o.m : "Look up below")}</>;
        })()}</div>
        {top && <>
          <p>Most flown aircraft</p>
          <h1>{top[0]}</h1>
          <p>{plural(top[1].length)} • {fmtDuration(ms(top[1]))}</p>
          <AircraftArt model={top[1][0].aircraftModel} tail="#ffffff" width={360} />
          {types.length > 1 && <div className="next">{types.slice(1, 3).map(([m, fs]) => <div key={m}><AircraftArt model={fs[0].aircraftModel} tail="#ffffff" width={220} /><b>{m}</b><span>{plural(fs.length)}</span></div>)}</div>}
        </>}
      </div>
      {!top && <div className="empty" style={{ padding: "80px 0" }}><b>No Aircraft Yet</b><span>Past flights with a known aircraft appear here.</span></div>}
      {top && <>
        <div className="sec2">
          <div className="hd"><h3>Aircraft Types</h3><ShareChip onClick={() => share(types.map(([m, fs]) => `${m}: ${fs.length}`).join("\n"))} /></div>
          <div className="seg7">{(["Flights", "Time", "Distance"] as const).map((b) => <button key={b} className={by === b ? "on" : ""} onClick={() => setBy(b)}>{b}</button>)}</div>
          {sorted.map(([m, fs]) => <div key={m} className="tybar"><span>{m}</span><div><i style={{ width: `${Math.max(3, (value(fs) / most) * 100)}%` }} /></div><em>{label(fs)}</em></div>)}
        </div>
        <div className="sec2">
          <div className="hd"><h3>Most Frequent Tails</h3></div>
          {!repeat.length && <div className="sec" style={{ marginTop: 8 }}>None, no repeat planes yet</div>}
          {repeat.map(([r, fs]) => <div key={r} className="regular"><AirlineBadge code={fs[0].airline} size={30} /><b>{r}</b><span>{plural(fs.length)}</span></div>)}
        </div>
        <AgesSection regs={[...new Set(known.map((f) => cleanReg(f.aircraftReg)).filter((x): x is string => !!x))].sort()} />
      </>}
      {list.length > 0 && (
        <div className="blueprint">
          <Cabin />
          <div className="figs">{fig("Eco", n(cabins, "Economy"))}{fig("Eco+", n(cabins, "Premium Economy"))}{fig("Business", n(cabins, "Business"))}{fig("First", n(cabins, "First Class"))}</div>
          <hr />
          <div className="figs">{fig("Favourite Seat", seats[0]?.[0] ?? "–")}{fig("Aisle", n(kinds, "Aisle"))}{fig("Middle", n(kinds, "Middle"))}{fig("Window", n(kinds, "Window"))}</div>
          {!cabins.length && !seats.length && <p>Add your seat and class on a flight's page to fill this in.</p>}
        </div>
      )}
      {(cabins.length > 0 || kinds.length > 0 || reasons.length > 0) && (
        <div className="sec2">
          <div className="hd"><h3>Class and Seat</h3></div>
          {([["Class", cabins], ["Seat", kinds], ["Reason", reasons]] as [string, [string, Flight[]][]][]).filter(([, g]) => g.length).map(([t, g]) => <Donut key={t} title={t} rows={g.map(([k, fs]) => [k, fs.length])} />)}
        </div>
      )}
      <div style={{ height: 50 }} />
    </div>
  );
}

function Donut({ title, rows }: { title: string; rows: [string, number][] }) {
  const total = rows.reduce((a, r) => a + r[1], 0);
  let at = 0;
  return (
    <div className="donut">
      <svg viewBox="0 0 42 42" width={112} height={112} role="img" aria-label={title}>
        {rows.map(([k, n], i) => { const part = (n / total) * 100, from = at; at += part; return <circle key={k} cx="21" cy="21" r="15.9" fill="none" stroke={COLORS[i % COLORS.length]} strokeWidth="6" pathLength={100} strokeDasharray={`${Math.max(0.5, part - (rows.length > 1 ? 1.5 : 0))} 100`} strokeDashoffset={25 - from} />; })}
        <text x="21" y="22.6" textAnchor="middle" fontSize="5" fill="currentColor">{title}</text>
      </svg>
      <div>{rows.map(([k, n], i) => <div key={k}><i style={{ background: COLORS[i % COLORS.length] }} /><span>{k}</span><b>{Math.round((n / total) * 100)}%</b><em>{n}</em></div>)}</div>
    </div>
  );
}

/** The front of a cabin seen from above, as a line drawing. */
function Cabin() {
  const seats: { x: number; y: number; w: number; h: number }[] = [];
  let x = 92;
  for (let row = 0; x < 365; row++) {
    const wide = row < 4, lanes = wide ? [0, 1, 3, 4] : [0, 1, 2, 4, 5, 6], step = 88 / (wide ? 5 : 7);
    lanes.forEach((l) => seats.push({ x, y: 12 + l * step, w: wide ? 14 : 9, h: step - 4 }));
    x += (wide ? 22 : 14) + (row === 3 ? 12 : 0);
  }
  return (
    <svg viewBox="0 0 362 110" width="100%" fill="none" stroke="rgba(255,255,255,.5)" aria-hidden>
      <path d="M366 2H95Q-85 55 95 108H366" strokeWidth="1.5" />
      {seats.map((s, i) => <rect key={i} x={s.x} y={s.y} width={s.w} height={s.h} rx="2.5" />)}
    </svg>
  );
}
