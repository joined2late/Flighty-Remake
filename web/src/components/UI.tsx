import { type ReactNode } from "react";
import type { Flight } from "../lib/types";
import { arrDelay, arrTime, depDelay, depTime, delayTone, fmtDuration, fmtTime, headline, phase, progress, relDay, toneColor, type Tone } from "../lib/flight";
import { terminalShort } from "../lib/extras";
import { airlineFor } from "../data/airlines";
import { AirlineBadge } from "./AirlineBadge";
import { MapView } from "./MapView";
import { Icon, Plane } from "./Icons";

export const tint = (t: Tone) => (t === "neutral" ? "var(--blue)" : toneColor[t]);

/** Progress line with an optional plane riding on it. */
export function Track({ value, color, plane = false }: { value: number; color: string; plane?: boolean }) {
  return (
    <div className="track">
      <div className="bar"><i style={{ width: `${value * 100}%`, background: color }} /></div>
      {plane && <span className="plane" style={{ left: `${Math.min(97, Math.max(3, value * 100))}%`, color }}><Plane size={14} style={{ transform: "rotate(90deg)" }} /></span>}
    </div>
  );
}

export function Pill({ text, tone = "neutral" }: { text: string; tone?: Tone }) {
  const c = tone === "neutral" ? "var(--label)" : toneColor[tone];
  return <span className="pill glass" style={{ color: c }}>{text}</span>;
}

export function Switch({ on, onChange }: { on: boolean; onChange: (v: boolean) => void }) {
  return <button className={`switch ${on ? "on" : ""}`} role="switch" aria-checked={on} onClick={() => onChange(!on)} />;
}

function statusTone(f: Flight, now: number): Tone {
  const p = phase(f, now);
  if (p === "cancelled" || p === "diverted") return "red";
  if (p === "landed" || p === "enroute" || p === "departed") return delayTone(arrDelay(f));
  if (p === "boarding") return delayTone(depDelay(f));
  return depDelay(f) >= 15 ? delayTone(depDelay(f)) : "neutral";
}

/** Flight card: route with big times, duration and progress, then a status strip. Same as the app. */
/** Flight row: countdown column, airline + code with the status, "City to City", then times with arrow icons. */
export function FlightCard({ f, now, onClick, divider = true }: { f: Flight; now: number; onClick?: () => void; divider?: boolean }) {
  const p = phase(f, now);
  const bad = p === "cancelled" || p === "diverted";
  const live = p !== "scheduled" || depTime(f) - now < 24 * 3600_000;
  const col = (delay: number) => (bad ? "var(--red)" : live ? toneColor[delayTone(delay)] : "var(--sec)");
  const lead = (() => {
    const state = (label: string, icon: ReactNode) => (
      <><span className="lead-ico">{icon}</span><span className="unit">{label}</span></>
    );
    if (p === "enroute" || p === "departed") return state("IN AIR", <Plane size={14} />);
    if (bad) return state(p === "cancelled" ? "CANCELLED" : "DIVERTED", <Icon name="close" size={13} strokeWidth={2.4} />);
    if (p === "landed") {
      if (now - arrTime(f) < 6 * 3600_000) return state("LANDED", <Icon name="check" size={14} strokeWidth={2.4} />);
      const d = new Date(depTime(f));
      return <><b className="big">{d.getDate()}</b><span className="unit">{d.toLocaleString("en", { month: "short" }).toUpperCase()}</span></>;
    }
    const mins = Math.max(0, Math.ceil((depTime(f) - now) / 60_000));
    const [big, small] = mins >= 48 * 60 ? [`${Math.floor(mins / 1440)}`, "DAYS"] : mins >= 60 ? [`${Math.floor(mins / 60)}h`, `${mins % 60} MINUTES`] : [`${mins}`, mins === 1 ? "MINUTE" : "MINUTES"];
    return <><b className="big num">{big}</b><span className="unit">{small}</span></>;
  })();
  const status = (() => {
    const s = (lead: string, value: string, color: string) => <><span className="sec">{lead}</span><b style={{ color }}>{value}</b></>;
    switch (p) {
      case "cancelled": return <b style={{ color: "var(--red)" }}>Cancelled</b>;
      case "diverted": return <b style={{ color: "var(--red)" }}>Diverted</b>;
      case "landed": return s("Landed ", arrDelay(f) >= 15 ? `${fmtDuration(arrDelay(f) * 60_000)} late` : "on time", toneColor[delayTone(arrDelay(f))]);
      case "enroute":
      case "departed": return s("Landing in ", fmtDuration(arrTime(f) - now), toneColor[delayTone(arrDelay(f))]);
      default:
        return live
          ? s("Departs ", depDelay(f) >= 15 ? `${fmtDuration(depDelay(f) * 60_000)} late` : "On Time", toneColor[delayTone(depDelay(f))])
          : <span className="sec">{relDay(depTime(f), f.dep.tz, now)}</span>;
    }
  })();
  const point = (dir: "up" | "down", code: string, time: number, tz: string, delay: number) => (
    <span className="pt" style={{ color: col(delay) }}>
      <span className={`arrow ${dir}`} style={{ background: col(delay) }}><Icon name="external" size={10} strokeWidth={3} color="#fff" /></span>
      {code} <span className="num">{fmtTime(time, tz)}</span>
    </span>
  );
  return (
    <button className={`frow press ${divider ? "div" : ""}`} onClick={onClick}>
      <div className="lead">{lead}</div>
      <div className="body">
        <div className="l1">
          <AirlineBadge code={f.airline} size={18} />
          <span className="sec code">{f.airline} {f.number}</span>
          <span className="st">{status}</span>
        </div>
        <div className="l2"><b>{f.dep.city}</b> <span className="sec">to</span> <b>{f.arr.city}</b></div>
        <div className="l3">{point("up", f.dep.iata, depTime(f), f.dep.tz, depDelay(f))}{point("down", f.arr.iata, arrTime(f), f.arr.tz, arrDelay(f))}</div>
      </div>
    </button>
  );
}

/** Map across the top with a frosted panel that holds the screen's content (like the app's MapScaffold). */
export function Scaffold({ flights, now, theme, mode = "active", selectedId, onSelect, onExpand, children }: {
  flights: Flight[]; now: number; theme: "light" | "dark"; mode?: "active" | "history"; selectedId?: string | null;
  onSelect?: (id: string) => void; onExpand?: () => void; children: ReactNode;
}) {
  return (
    <div className="screen">
      <div className="map">
        <MapView flights={flights} now={now} selectedId={selectedId} bottomInset={120} style={mode} theme={theme} onSelect={onSelect} />
      </div>
      <div className="scroller">
        <div className="map-spacer" onClick={onExpand}>
          {onExpand && (
            <button className="gbtn glass map-fab" onClick={(e) => { e.stopPropagation(); onExpand(); }} aria-label="Expand map"><Icon name="expand" size={18} /></button>
          )}
        </div>
        <div className="panel">
          <div className="grabber" />
          {children}
        </div>
      </div>
    </div>
  );
}

export function SectionTitle({ children, trailing }: { children: ReactNode; trailing?: ReactNode }) {
  return <div className="section"><span>{children}</span>{trailing && <span style={{ textTransform: "none", letterSpacing: 0 }}>{trailing}</span>}</div>;
}
