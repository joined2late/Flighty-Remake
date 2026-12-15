import type { Flight } from "../lib/types";
import { arrDelay, arrTime, depDelay, depTime, delayTone, fmtDuration, fmtTime, headline, phase, progress, relDay, toneColor } from "../lib/flight";
import { terminalShort } from "../lib/extras";
import { buildFlight, place } from "../lib/demo";
import { airportFor } from "../data/airports";
import { airlineFor } from "../data/airlines";
import { AircraftArt } from "../components/AircraftArt";
import { AirlineBadge } from "../components/AirlineBadge";
import { Track, tint } from "../components/UI";
import { Icon, Plane } from "../components/Icons";

// Simulated Home Screen widgets, Lock Screen, Live Activity and Dynamic Island.
// They mirror the iPhone app's widget extension views.

export type Stage = "mine" | "later" | "boarding" | "air" | "landed";

/** A QF 11 at a chosen stage, with gate and baggage filled in; or the user's own featured flight. */
export function sampleFlight(stage: Stage, now: number, mine: Flight | null): Flight | null {
  if (stage === "mine") return mine;
  const syd = place(airportFor("SYD")!), lax = place(airportFor("LAX")!);
  const block = 13 * 3600_000 + 40 * 60_000;
  const dep = stage === "later" ? now + 5 * 3600_000 : stage === "boarding" ? now + 25 * 60_000 : stage === "air" ? now - 5 * 3600_000 : now - block - 12 * 60_000;
  const f = buildFlight("QF", "11", syd, lax, dep);
  return {
    ...f, depEst: dep, arrEst: f.arrSched, depActual: stage === "air" || stage === "landed" ? dep : undefined,
    arrActual: stage === "landed" ? f.arrSched : undefined,
    depTerminal: "1", depGate: "35", seat: "54A", arrTerminal: "B", arrGate: "154", baggage: "6",
  };
}

/** Live countdown text with seconds in the final hour, like the Live Activity timer. */
export function countdown(target: number, now: number): string {
  const s = Math.max(0, Math.round((target - now) / 1000));
  const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
  return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${String(sec).padStart(2, "0")}` : `${m}:${String(sec).padStart(2, "0")}`;
}

const target = (f: Flight, now: number) => (["enroute", "departed", "landed"].includes(phase(f, now)) ? arrTime(f) : depTime(f));
const detail = (f: Flight, now: number) => {
  const p = phase(f, now);
  if (p === "enroute" || p === "departed" || p === "landed") {
    const parts = [f.arrGate && `Gate ${f.arrGate}`, f.baggage && `Belt ${f.baggage}`].filter(Boolean);
    return parts.length ? parts.join(" · ") : f.arrTerminal ? terminalShort(f.arrTerminal) : "";
  }
  const parts = [f.depGate && `Gate ${f.depGate}`, f.seat && `Seat ${f.seat}`].filter(Boolean);
  return parts.length ? parts.join(" · ") : f.depTerminal ? terminalShort(f.depTerminal) : "";
};
const statusText = (f: Flight, now: number) => {
  const p = phase(f, now);
  if (p === "scheduled") return `Departs in ${countdown(depTime(f), now)}`;
  if (p === "boarding") return `Boarding · departs in ${countdown(depTime(f), now)}`;
  if (p === "enroute" || p === "departed") return `Lands in ${countdown(arrTime(f), now)}`;
  return headline(f, now).title;
};

// ---------- Widgets ----------

type Sky = "night" | "dawn" | "day" | "dusk";
/** The sky where the flight is: the departure airport's time before departure, the arrival airport's afterwards. */
function skyOf(f: Flight | null, now: number): Sky {
  if (!f) return "day";
  const p = phase(f, now), before = p === "scheduled" || p === "boarding";
  const h = +new Intl.DateTimeFormat("en-GB", { timeZone: (before ? f.dep : f.arr).tz, hour: "2-digit", hourCycle: "h23" }).format(p === "scheduled" ? depTime(f) : now);
  return h >= 5 && h < 8 ? "dawn" : h >= 8 && h < 17 ? "day" : h >= 17 && h < 20 ? "dusk" : "night";
}
const there = (f: Flight, now: number) => ["enroute", "departed", "landed"].includes(phase(f, now));

const Art = ({ f }: { f: Flight }) => <div className="wart"><AircraftArt model={f.aircraftModel} airline={f.airline} tail={airlineFor(f.airline).color} width={400} /></div>;
const Line = ({ f, now }: { f: Flight; now: number }) => {
  const p = Math.max(0.04, Math.min(0.96, progress(f, now))) * 100;
  return <div className="wline"><i style={{ width: `${p}%` }} /><span style={{ left: `${p}%` }}><Plane size={15} style={{ transform: "rotate(90deg)" }} /></span></div>;
};
const Chip = ({ m }: { m: number }) => <span className="wchip" style={{ background: m >= 45 ? "#d92d20" : m >= 2 ? "#c2620a" : "#168a40" }}>{delayWord(m)}</span>;
function Tiles({ f, now }: { f: Flight; now: number }) {
  const a = there(f, now), gate = a ? f.arrGate : f.depGate;
  const tile = (l: string, v?: string, y = false) => <div className={y && v ? "y" : ""}><span>{l}</span><b>{v ?? "–"}</b></div>;
  return <div className="wtiles">{tile("TERMINAL", (a ? f.arrTerminal : f.depTerminal)?.replace("Terminal ", ""))}{tile("GATE", gate, true)}{a ? tile("BAGS", f.baggage, true) : tile("SEAT", f.seat)}</div>;
}
function Route({ f, now, size }: { f: Flight; now: number; size: number }) {
  const end = (p: Flight["dep"], t: number, sched: number, d: number, right = false) => (
    <div className="num" style={{ textAlign: right ? "right" : "left" }}><b style={{ font: `800 ${size}px/1.05 var(--rounded)`, display: "block" }}>{p.iata}</b><span style={{ fontSize: 13, fontWeight: 800, whiteSpace: "nowrap" }}>{fmtTime(t, p.tz)}</span>{Math.abs(d) >= 2 && <s style={{ display: "block", fontSize: 10, fontWeight: 700, opacity: 0.7 }}>{fmtTime(sched, p.tz)}</s>}</div>
  );
  return <div style={{ display: "flex", alignItems: "center", gap: 8 }}>{end(f.dep, depTime(f), f.depSched, depDelay(f))}<div style={{ flex: 1, minWidth: 0 }}><Art f={f} /><Line f={f} now={now} /></div>{end(f.arr, arrTime(f), f.arrSched, arrDelay(f), true)}</div>;
}
const Count = ({ f, now, size }: { f: Flight; now: number; size: number }) => { const h = headline(f, now); return <div style={{ textAlign: "right", flex: "none" }}><div className="num" style={{ font: `800 ${size}px/1.1 var(--rounded)`, whiteSpace: "nowrap" }}>{h.countdown}</div><div style={{ fontSize: 11, fontWeight: 700, opacity: 0.8 }}>{h.label}</div></div>; };
const Empty = () => (
  <div className="widget sky-day" style={{ height: "100%", display: "flex", flexDirection: "column" }}>
    <div className="wart" style={{ flex: 1 }}><AircraftArt model="Airbus A350-900" tail="#0a84ff" width={220} /></div>
    <div style={{ font: "800 18px var(--rounded)" }}>No flights yet</div><div style={{ fontSize: 12, fontWeight: 700, opacity: 0.8 }}>Add one in the app</div>
  </div>
);

export function SmallWidget({ f, now }: { f: Flight | null; now: number }) {
  if (!f) return <Empty />;
  const h = headline(f, now), a = there(f, now), gate = a ? f.arrGate : f.depGate;
  return (
    <div className={`widget sky-${skyOf(f, now)}`} style={{ height: "100%", display: "flex", flexDirection: "column" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
        <AirlineBadge code={f.airline} size={24} /><span style={{ font: "800 13px var(--rounded)", flex: 1, whiteSpace: "nowrap" }}>{f.airline} {f.number}</span>{gate && <GatePill icon={a ? "landing" : "walk"} text={gate} />}
      </div>
      <div style={{ flex: 1, display: "grid", alignItems: "center" }}><Art f={f} /></div>
      <div className="num" style={{ font: "800 26px/1.1 var(--rounded)", whiteSpace: "nowrap" }}>{h.countdown}</div>
      <div style={{ fontSize: 11, fontWeight: 700, opacity: 0.8 }}>{h.label}</div>
      <div style={{ display: "flex", alignItems: "center", gap: 6, font: "800 15px var(--rounded)", marginTop: 2 }}>{f.dep.iata}<div style={{ flex: 1 }}><Line f={f} now={now} /></div>{f.arr.iata}</div>
    </div>
  );
}

export function MediumWidget({ f, now }: { f: Flight | null; now: number }) {
  if (!f) return <Empty />;
  return (
    <div className={`widget sky-${skyOf(f, now)}`} style={{ height: "100%", display: "flex", flexDirection: "column", justifyContent: "space-between" }}>
      <div style={{ display: "flex", gap: 8 }}>
        <AirlineBadge code={f.airline} size={30} />
        <div style={{ flex: 1 }}><div style={{ font: "800 16px/1.2 var(--rounded)" }}>{f.airline} {f.number}</div><Chip m={there(f, now) ? arrDelay(f) : depDelay(f)} /></div>
        <Count f={f} now={now} size={24} />
      </div>
      <Route f={f} now={now} size={25} />
      <Tiles f={f} now={now} />
    </div>
  );
}

export function LargeWidget({ flights, now }: { flights: Flight[]; now: number }) {
  const f = flights[0];
  if (!f) return <Empty />;
  return (
    <div className={`widget sky-${skyOf(f, now)}`} style={{ height: "100%", display: "flex", flexDirection: "column", gap: 10 }}>
      <div style={{ display: "flex", gap: 10 }}>
        <AirlineBadge code={f.airline} size={36} />
        <div style={{ flex: 1, minWidth: 0 }}><div style={{ font: "800 17px/1.2 var(--rounded)" }}>{f.dep.city} to {f.arr.city}</div><div style={{ fontSize: 12, fontWeight: 700, opacity: 0.8 }}>{f.airline} {f.number} · {relDay(depTime(f), f.dep.tz, now)}</div></div>
        <Count f={f} now={now} size={22} />
      </div>
      <Route f={f} now={now} size={28} />
      <Tiles f={f} now={now} />
      {flights.slice(1, 3).map((x) => (
        <div key={x.id} className="wrow">
          <AirlineBadge code={x.airline} size={32} />
          <div style={{ flex: 1 }}>
            <div style={{ font: "800 17px/1.2 var(--rounded)", display: "flex", alignItems: "center", gap: 5 }}>{x.dep.iata}<Plane size={12} style={{ transform: "rotate(90deg)", opacity: 0.8 }} />{x.arr.iata}</div>
            <div style={{ fontSize: 12, fontWeight: 700, opacity: 0.8 }}>{x.airline} {x.number} · {relDay(depTime(x), x.dep.tz, now)} {fmtTime(depTime(x), x.dep.tz)}</div>
          </div>
          <Count f={x} now={now} size={17} />
        </div>
      ))}
    </div>
  );
}

// ---------- Live Activity ----------

function delayWord(min: number): string {
  if (min <= -2) return `${fmtDuration(-min * 60_000)} Early`;
  if (min < 2) return "On Time";
  return `${fmtDuration(min * 60_000)} Late`;
}

export function GatePill({ icon, text }: { icon: "walk" | "landing" | "bag"; text: string }) {
  return <span className="gpill"><Icon name={icon} size={11} strokeWidth={2.6} />{text}</span>;
}

export function LiveBanner({ f, now }: { f: Flight; now: number }) {
  const p = phase(f, now), a = there(f, now);
  const word = a && p !== "landed" ? "until gate arrival" : p === "boarding" ? "boarding, until departure" : p === "scheduled" ? "until departure" : "";
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
      <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
        <AirlineBadge code={f.airline} size={26} /><b style={{ font: "800 16px var(--rounded)" }}>{f.airline} {f.number}</b><Chip m={a ? arrDelay(f) : depDelay(f)} />
        <div style={{ marginLeft: "auto", textAlign: "right" }}><div className="num" style={{ font: "800 22px/1.1 var(--rounded)" }}>{word ? countdown(target(f, now), now) : statusText(f, now)}</div><div style={{ fontSize: 11, fontWeight: 700, opacity: 0.8 }}>{word}</div></div>
      </div>
      <Route f={f} now={now} size={24} />
      <Tiles f={f} now={now} />
    </div>
  );
}

export function Island({ f, now, expanded, onToggle }: { f: Flight | null; now: number; expanded: boolean; onToggle: () => void }) {
  if (!f) return <div className="island" />;
  const c = tint(headline(f, now).tone);
  if (!expanded) {
    return (
      <div className="island compact" onClick={onToggle} title="Tap to expand">
        <span className="num" style={{ display: "inline-flex", alignItems: "center", gap: 5, color: c }}><Icon name={phase(f, now) === "enroute" || phase(f, now) === "departed" ? "landing" : "takeoff"} size={14} color={c} /> {countdown(target(f, now), now)}</span>
        {(() => { const air = phase(f, now) === "enroute" || phase(f, now) === "departed" || phase(f, now) === "landed"; const g = air ? f.arrGate : f.depGate; return g ? <GatePill icon={air ? "landing" : "walk"} text={g} /> : <span>{air ? f.arr.iata : f.dep.iata}</span>; })()}
      </div>
    );
  }
  return (
    <div className="island expanded" onClick={onToggle}>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start" }}>
        <div><div style={{ font: "800 24px var(--rounded)" }}>{f.dep.iata}</div><div style={{ fontSize: 12, fontWeight: 700, color: toneColor[delayTone(depDelay(f))] }}>{fmtTime(depTime(f), f.dep.tz)}</div></div>
        <div style={{ display: "flex", gap: 6, alignItems: "center", fontSize: 12, fontWeight: 700, marginTop: 4 }}><AirlineBadge code={f.airline} size={20} />{f.airline} {f.number}</div>
        <div style={{ textAlign: "right" }}><div style={{ font: "800 24px var(--rounded)" }}>{f.arr.iata}</div><div style={{ fontSize: 12, fontWeight: 700, color: toneColor[delayTone(arrDelay(f))] }}>{fmtTime(arrTime(f), f.arr.tz)}</div></div>
      </div>
      <div style={{ marginTop: 10 }}><Track value={progress(f, now)} color={c} /></div>
      <div style={{ display: "flex", justifyContent: "space-between", fontSize: 13, marginTop: 8 }}>
        <span className="num" style={{ color: c, fontWeight: 700 }}>{statusText(f, now)}</span>
        <span style={{ opacity: 0.6 }}>{detail(f, now)}</span>
      </div>
    </div>
  );
}

// ---------- Screens ----------

export function HomeScreen({ f, upcoming, now, dark, openApp }: { f: Flight | null; upcoming: Flight[]; now: number; dark: boolean; openApp: () => void }) {
  const apps = [["Messages", "message", "#34c759"], ["Maps", "map", "#4cd964"], ["Wallet", "wallet", "#1c1c1e"], ["Weather", "cloudSun", "#3a8ee6"]];
  return (
    <div className="screen">
      <div className={`wallpaper ${dark ? "dark" : ""}`} />
      <div className="home">
        <div className="w-s" onClick={openApp} style={{ cursor: "pointer" }}><SmallWidget f={f} now={now} /></div>
        {apps.map(([n, e, c]) => <div className="app" key={n}><div className="ic" style={{ background: c }}><Icon name={e} size={32} color="#fff" /></div>{n}</div>)}
        <div className="app" onClick={openApp} style={{ cursor: "pointer" }}><div className="ic" style={{ background: "#0b0b0f" }}><img src={`${import.meta.env.BASE_URL}apple-touch-icon.png`} alt="" style={{ width: 62, height: 62, borderRadius: 15 }} /></div>Window Seat</div>
        <div className="app"><div className="ic" style={{ background: "#ff9500" }}><Icon name="camera" size={32} color="#fff" /></div>Camera</div>
        <div className="w-m" onClick={openApp} style={{ cursor: "pointer" }}><MediumWidget f={f} now={now} /></div>
        <div className="w-l" onClick={openApp} style={{ cursor: "pointer" }}><LargeWidget flights={upcoming} now={now} /></div>
      </div>
      <div className="dock glass">
        {["phone", "compass", "mail", "music"].map((e) => <div key={e} className="app"><div className="ic" style={{ background: "rgba(255,255,255,.25)" }}><Icon name={e} size={30} color="#fff" /></div></div>)}
      </div>
    </div>
  );
}

export function LockScreen({ f, now, dark, openApp }: { f: Flight | null; now: number; dark: boolean; openApp: () => void }) {
  const d = new Date(now);
  const h = f ? headline(f, now) : null;
  return (
    <div className="screen">
      <div className={`wallpaper ${dark ? "dark" : ""}`} />
      <div className="lock">
        <div className="date">{new Intl.DateTimeFormat("en-AU", { weekday: "long", day: "numeric", month: "long" }).format(d)}</div>
        <div className="clock num">{new Intl.DateTimeFormat("en-AU", { hour: "numeric", minute: "2-digit", hour12: false }).format(d)}</div>
        {f && h && (
          <div className="lw">
            <div style={{ width: 72, height: 72, borderRadius: "50%", display: "grid", placeItems: "center", padding: 0, textAlign: "center", fontSize: 11 }}>
              <div><div style={{ display: "grid", placeItems: "center" }}><Plane size={14} style={{ transform: "rotate(90deg)" }} /></div><b className="num">{h.countdown.split(" ")[0]}</b></div>
            </div>
            <div style={{ minWidth: 170 }}>
              <div style={{ fontWeight: 800, fontSize: 15, display: "flex", alignItems: "center", gap: 5 }}><Plane size={14} style={{ transform: "rotate(90deg)" }} /> {f.airline} {f.number} {f.dep.iata}→{f.arr.iata}</div>
              <div className="num" style={{ fontSize: 13 }}>{h.title}</div>
              <div style={{ fontSize: 12, opacity: 0.85 }}>{detail(f, now)}</div>
            </div>
          </div>
        )}
        {f && phase(f, now) !== "cancelled" && (now > depTime(f) - 4 * 3600_000) && now < arrTime(f) + 30 * 60_000 && (
          <div className={`la sky-${skyOf(f, now)}`} onClick={openApp} style={{ cursor: "pointer", color: "#fff" }}><LiveBanner f={f} now={now} /></div>
        )}
        {f && now <= depTime(f) - 4 * 3600_000 && (
          <div className="la" style={{ textAlign: "center", fontSize: 13 }}>
            <span className="sec">The Live Activity appears 4 hours before departure ({fmtDuration(depTime(f) - 4 * 3600_000 - now)} from now).</span>
          </div>
        )}
        <div className="bottom"><div><Icon name="flashlight" size={22} color="#fff" /></div><div><Icon name="camera" size={22} color="#fff" /></div></div>
      </div>
    </div>
  );
}
