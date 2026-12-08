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
export function FlightCard({ f, now, onClick }: { f: Flight; now: number; onClick?: () => void }) {
  const p = phase(f, now);
  const h = headline(f, now);
  const tone = statusTone(f, now);
  const color = tone === "neutral" ? "var(--sec)" : toneColor[tone];
  const status = (() => {
    switch (p) {
      case "cancelled": return "Cancelled";
      case "diverted": return "Diverted";
      case "landed": return arrDelay(f) >= 15 ? `Landed ${fmtDuration(arrDelay(f) * 60_000)} late` : "Landed on time";
      case "enroute":
      case "departed": return `In the air · lands in ${h.countdown}`;
      case "boarding": return "Boarding";
      default: return depDelay(f) >= 15 ? `Delayed ${fmtDuration(depDelay(f) * 60_000)} · departs in ${h.countdown}` : `Departs in ${h.countdown}`;
    }
  })();
  const place = p === "landed" || p === "enroute" || p === "departed"
    ? (f.baggage ? `Belt ${f.baggage}` : f.arrGate ? `Gate ${f.arrGate}` : f.arrTerminal ? terminalShort(f.arrTerminal) : "")
    : [f.depTerminal && terminalShort(f.depTerminal), f.depGate && `Gate ${f.depGate}`].filter(Boolean).join(" · ");
  const end = (code: string, time: number, tz: string, city: string, delay: number, right = false) => (
    <div className={`end ${right ? "r" : ""}`}>
      <div className="code">{code}</div>
      <div className="time num" style={{ color: Math.abs(delay) >= 15 ? toneColor[delayTone(delay)] : undefined }}>{fmtTime(time, tz)}</div>
      <div className="city">{city}</div>
    </div>
  );
  return (
    <button className="tile fcard press" onClick={onClick}>
      <div className="top">
        <AirlineBadge code={f.airline} size={26} />
        <b>{f.airline} {f.number}</b>
        <span className="sec" style={{ flex: 1, whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>{airlineFor(f.airline).name}</span>
        <span className="sec">{relDay(depTime(f), f.dep.tz, now)}</span>
      </div>
      <div className="route">
        {end(f.dep.iata, depTime(f), f.dep.tz, f.dep.city, depDelay(f))}
        <div className="mid">
          {fmtDuration(arrTime(f) - depTime(f))}
          <Track value={progress(f, now)} color={tint(tone)} plane={p === "enroute" || p === "departed"} />
        </div>
        {end(f.arr.iata, arrTime(f), f.arr.tz, f.arr.city, arrDelay(f), true)}
      </div>
      <div className="strip" style={{ background: tone === "neutral" ? "var(--tile)" : `color-mix(in srgb, ${toneColor[tone]} 14%, transparent)` }}>
        <span className="dot" style={{ background: color }} />
        <span className="grow">{status}</span>
        <span className="sec">{place}</span>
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
