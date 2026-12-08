import type { Flight } from "../lib/types";
import { arrDelay, arrTime, depDelay, depTime, delayTone, fmtDuration, fmtTime, headline, phase, progress, relDay, toneColor } from "../lib/flight";
import { terminalShort } from "../lib/extras";
import { buildFlight, place } from "../lib/demo";
import { airportFor } from "../data/airports";
import { airlineFor } from "../data/airlines";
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

export function SmallWidget({ f, now }: { f: Flight | null; now: number }) {
  if (!f) return <div className="widget" style={{ height: "100%", display: "grid", placeItems: "center", textAlign: "center", color: "var(--sec)", fontSize: 13 }}><div><div style={{ display: "grid", placeItems: "center", marginBottom: 4 }}><Plane size={24} style={{ transform: "rotate(90deg)" }} /></div>No upcoming flights</div></div>;
  const h = headline(f, now);
  const flying = ["enroute", "departed"].includes(phase(f, now));
  return (
    <div className="widget" style={{ height: "100%", display: "flex", flexDirection: "column" }}>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
        <AirlineBadge code={f.airline} size={26} /><span className="sec" style={{ fontSize: 12, fontWeight: 600 }}>{f.airline} {f.number}</span>
      </div>
      <div style={{ flex: 1 }} />
      <div style={{ font: "700 18px var(--rounded)" }}>{f.dep.iata} → {f.arr.iata}</div>
      <div className="num" style={{ font: "700 22px var(--rounded)", color: tint(h.tone) }}>{h.countdown}</div>
      <div className="sec" style={{ fontSize: 11 }}>{h.label}</div>
      {flying ? <Track value={progress(f, now)} color={tint(h.tone)} /> : <div style={{ fontSize: 11, fontWeight: 600, marginTop: 2 }}>{detail(f, now)}</div>}
    </div>
  );
}

export function MediumWidget({ f, now }: { f: Flight | null; now: number }) {
  if (!f) return <SmallWidget f={null} now={now} />;
  const h = headline(f, now);
  const end = (code: string, time: number, tz: string, delay: number, right = false) => (
    <div style={{ textAlign: right ? "right" : "left" }}>
      <div style={{ font: "700 22px var(--rounded)" }}>{code}</div>
      <div style={{ fontSize: 12, fontWeight: 600, color: toneColor[delayTone(delay)] }}>{fmtTime(time, tz)}</div>
    </div>
  );
  return (
    <div className="widget" style={{ height: "100%", display: "flex", flexDirection: "column", gap: 8 }}>
      <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
        <AirlineBadge code={f.airline} size={32} />
        <div style={{ flex: 1 }}><div style={{ fontSize: 15, fontWeight: 600 }}>{f.airline} {f.number}</div><div className="sec" style={{ fontSize: 12 }}>{airlineFor(f.airline).name}</div></div>
        <div style={{ textAlign: "right" }}><div className="num" style={{ font: "700 20px var(--rounded)", color: tint(h.tone) }}>{h.countdown}</div><div className="sec" style={{ fontSize: 11 }}>{h.label}</div></div>
      </div>
      <div style={{ display: "flex", alignItems: "flex-end", gap: 10 }}>
        {end(f.dep.iata, depTime(f), f.dep.tz, depDelay(f))}
        <div style={{ flex: 1, paddingBottom: 6 }}><Track value={progress(f, now)} color={tint(h.tone)} plane /></div>
        {end(f.arr.iata, arrTime(f), f.arr.tz, arrDelay(f), true)}
      </div>
      <div className="sec" style={{ fontSize: 12, fontWeight: 500 }}>{detail(f, now)}</div>
    </div>
  );
}

export function LargeWidget({ flights, now }: { flights: Flight[]; now: number }) {
  return (
    <div className="widget" style={{ height: "100%", display: "flex", flexDirection: "column", gap: 10 }}>
      <div style={{ font: "700 20px var(--rounded)" }}>My Flights</div>
      {flights.length === 0 && <div className="sec" style={{ margin: "auto" }}>No upcoming flights</div>}
      {flights.slice(0, 3).map((f) => {
        const h = headline(f, now);
        return (
          <div key={f.id} style={{ background: "var(--tile)", borderRadius: 16, padding: 10 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
              <AirlineBadge code={f.airline} size={34} />
              <div style={{ flex: 1 }}>
                <div style={{ font: "700 17px var(--rounded)" }}>{f.dep.iata} → {f.arr.iata}</div>
                <div className="sec" style={{ fontSize: 12 }}>{f.airline} {f.number} · {relDay(depTime(f), f.dep.tz, now)} {fmtTime(depTime(f), f.dep.tz)}</div>
              </div>
              <div style={{ textAlign: "right" }}><div className="num" style={{ font: "700 17px var(--rounded)", color: tint(h.tone) }}>{h.countdown}</div><div className="sec" style={{ fontSize: 11 }}>{h.label}</div></div>
            </div>
            {["enroute", "departed"].includes(phase(f, now)) && <Track value={progress(f, now)} color={tint(h.tone)} />}
          </div>
        );
      })}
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
  const c = tint(headline(f, now).tone);
  const p = phase(f, now);
  const air = p === "departed" || p === "enroute";
  const left = [f.depTerminal && terminalShort(f.depTerminal), delayWord(depDelay(f))].filter(Boolean).join(" • ");
  const right = [delayWord(arrDelay(f)), f.arrTerminal && terminalShort(f.arrTerminal)].filter(Boolean).join(" • ");
  return (
    <div>
      <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
        <AirlineBadge code={f.airline} size={24} />
        <div style={{ flex: 1, fontSize: 15, fontWeight: 600 }}>{f.airline}{f.number}</div>
        {f.booking && <div className="sec" style={{ fontSize: 13, fontWeight: 600 }}>#{f.booking}</div>}
      </div>
      <div className="num" style={{ display: "flex", alignItems: "baseline", gap: 6, marginTop: 8 }}>
        <span style={{ font: "700 24px var(--rounded)" }}>{f.dep.iata}</span>
        <span style={{ fontSize: 15, fontWeight: 600, color: toneColor[delayTone(depDelay(f))] }}>{fmtTime(depTime(f), f.dep.tz)}</span>
        <span className="sec" style={{ flex: 1, textAlign: "center", alignSelf: "center", display: "grid", placeItems: "center" }}><Plane size={13} style={{ transform: "rotate(90deg)" }} /></span>
        <span style={{ fontSize: 15, fontWeight: 600, color: toneColor[delayTone(arrDelay(f))] }}>{fmtTime(arrTime(f), f.arr.tz)}</span>
        <span style={{ font: "700 24px var(--rounded)" }}>{f.arr.iata}</span>
      </div>
      <div className="sec" style={{ display: "flex", justifyContent: "space-between", fontSize: 12, fontWeight: 500, marginTop: 2 }}><span>{left}</span><span>{right}</span></div>
      {air ? (
        <>
          <div style={{ marginTop: 8 }}><Track value={progress(f, now)} color={c} /></div>
          <div style={{ display: "flex", alignItems: "baseline", gap: 8, marginTop: 6 }}>
            <span className="num" style={{ font: "700 19px var(--rounded)", color: c }}>{countdown(arrTime(f), now)}</span>
            <span className="sec" style={{ fontSize: 10, fontWeight: 600, letterSpacing: 0.5 }}>UNTIL GATE ARRIVAL</span>
            <span style={{ flex: 1 }} />
            {f.arrGate && <GatePill icon="landing" text={f.arrGate} />}
            {f.baggage && <GatePill icon="bag" text={f.baggage} />}
          </div>
        </>
      ) : p === "scheduled" || p === "boarding" ? (
        <div style={{ display: "flex", alignItems: "center", marginTop: 8 }}>
          <span className="num" style={{ flex: 1, fontSize: 15, fontWeight: 600, color: c }}>{p === "boarding" ? "Boarding • Departs in " : "Departs Gate in "}{countdown(depTime(f), now)}</span>
          {f.depGate && <GatePill icon="walk" text={f.depGate} />}
        </div>
      ) : (
        <div style={{ display: "flex", alignItems: "center", marginTop: 8 }}>
          <span className="num" style={{ flex: 1, fontSize: 15, fontWeight: 600, color: c }}>{statusText(f, now)}</span>
          {f.baggage && <GatePill icon="bag" text={f.baggage} />}
        </div>
      )}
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
        <div><div style={{ font: "700 24px var(--rounded)" }}>{f.dep.iata}</div><div style={{ fontSize: 12, fontWeight: 600, color: toneColor[delayTone(depDelay(f))] }}>{fmtTime(depTime(f), f.dep.tz)}</div></div>
        <div style={{ display: "flex", gap: 6, alignItems: "center", fontSize: 12, fontWeight: 600, marginTop: 4 }}><AirlineBadge code={f.airline} size={20} />{f.airline} {f.number}</div>
        <div style={{ textAlign: "right" }}><div style={{ font: "700 24px var(--rounded)" }}>{f.arr.iata}</div><div style={{ fontSize: 12, fontWeight: 600, color: toneColor[delayTone(arrDelay(f))] }}>{fmtTime(arrTime(f), f.arr.tz)}</div></div>
      </div>
      <div style={{ marginTop: 10 }}><Track value={progress(f, now)} color={c} /></div>
      <div style={{ display: "flex", justifyContent: "space-between", fontSize: 13, marginTop: 8 }}>
        <span className="num" style={{ color: c, fontWeight: 600 }}>{statusText(f, now)}</span>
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
              <div style={{ fontWeight: 700, fontSize: 15, display: "flex", alignItems: "center", gap: 5 }}><Plane size={14} style={{ transform: "rotate(90deg)" }} /> {f.airline} {f.number} {f.dep.iata}→{f.arr.iata}</div>
              <div className="num" style={{ fontSize: 13 }}>{h.title}</div>
              <div style={{ fontSize: 12, opacity: 0.85 }}>{detail(f, now)}</div>
            </div>
          </div>
        )}
        {f && phase(f, now) !== "cancelled" && (now > depTime(f) - 4 * 3600_000) && now < arrTime(f) + 30 * 60_000 && (
          <div className="la" onClick={openApp} style={{ cursor: "pointer" }}><LiveBanner f={f} now={now} /></div>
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
