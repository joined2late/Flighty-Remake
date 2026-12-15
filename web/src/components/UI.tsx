import { createContext, useContext, useRef, useState, type ReactNode } from "react";
import type { Flight } from "../lib/types";
import { arrDelay, arrTime, depDelay, depTime, delayTone, fmtDuration, fmtTime, phase, relDay, toneColor, type Tone } from "../lib/flight";
import { useAppState } from "../lib/store";
import { AirlineBadge } from "./AirlineBadge";
import { MapView } from "./MapView";
import { Close, Icon, Locate, Plane, Share } from "./Icons";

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

export function Switch({ on, onChange }: { on: boolean; onChange: (v: boolean) => void }) {
  return <button className={`switch ${on ? "on" : ""}`} role="switch" aria-checked={on} onClick={() => onChange(!on)} />;
}

/** Small filled circle with a white arrow: up-right for departure, down-right for arrival. */
export function DirDot({ dir, color, size = 16 }: { dir: "up" | "down"; color: string; size?: number }) {
  return (
    <span className={`dirdot ${dir}`} style={{ background: color, width: size, height: size }}>
      <Icon name="external" size={size * 0.62} strokeWidth={3.2} color={color === "var(--label)" ? "var(--sheet)" : "#fff"} />
    </span>
  );
}

/** Flight row: countdown column, airline + code with the status, "City to City", then times with arrow icons. */
export function FlightCard({ f, now, onClick, divider = true, lead: customLead }: { f: Flight; now: number; onClick?: () => void; divider?: boolean; lead?: ReactNode }) {
  const p = phase(f, now);
  const bad = p === "cancelled" || p === "diverted";
  const live = p !== "scheduled" || depTime(f) - now < 24 * 3600_000;
  const col = (delay: number) => (bad ? "var(--red)" : live ? toneColor[delayTone(delay)] : "var(--sec)");
  const lead = (() => {
    const state = (label: string, icon: ReactNode) => (
      <><span className="lead-ico">{icon}</span><span className="unit">{label}</span></>
    );
    if (p === "enroute" || p === "departed") return state("IN AIR", <Plane size={15} />);
    if (bad) return state(p === "cancelled" ? "CANCELLED" : "DIVERTED", <Icon name="close" size={13} strokeWidth={2.4} />);
    if (p === "landed") {
      if (now - arrTime(f) < 6 * 3600_000) return state("LANDED", <Icon name="check" size={14} strokeWidth={2.4} />);
      const d = new Date(depTime(f));
      return <><b className="big">{d.getDate()}</b><span className="unit">{d.toLocaleString("en", { month: "short" }).toUpperCase()}</span></>;
    }
    const mins = Math.max(0, Math.ceil((depTime(f) - now) / 60_000));
    const [big, small] = mins >= 48 * 60 ? [`${Math.floor(mins / 1440)}`, "DAYS"] : mins >= 10 * 60 ? [`${Math.floor(mins / 60)}`, "HOURS"] : mins >= 60 ? [`${Math.floor(mins / 60)}h`, `${mins % 60} MINUTES`] : [`${mins}`, mins === 1 ? "MINUTE" : "MINUTES"];
    return <><b className="big num">{big}</b><span className="unit">{small}</span></>;
  })();
  const status = (() => {
    const s = (lead: string, value: string, color: string) => <><span className="sec">{lead}</span><b style={{ color }}>{value}</b></>;
    switch (p) {
      case "cancelled": return <b style={{ color: "var(--red)" }}>Cancelled</b>;
      case "diverted": return <b style={{ color: "var(--red)" }}>Diverted</b>;
      case "landed": return s("Landed ", arrDelay(f) >= 15 ? `${fmtDuration(arrDelay(f) * 60_000)} late` : "On Time", toneColor[delayTone(arrDelay(f))]);
      case "enroute":
      case "departed": return s("Landing in ", fmtDuration(arrTime(f) - now), toneColor[delayTone(arrDelay(f))]);
      default:
        return live
          ? s("Departs ", depDelay(f) >= 15 ? `${fmtDuration(depDelay(f) * 60_000)} late` : "On Time", toneColor[delayTone(depDelay(f))])
          : <span className="sec">{relDay(depTime(f), f.dep.tz, now)}</span>;
    }
  })();
  const nextDay = (t: number, tz: string, ref: number, rtz: string) => {
    const day = (x: number, z: string) => new Intl.DateTimeFormat("en-CA", { timeZone: z, year: "numeric", month: "2-digit", day: "2-digit" }).format(x);
    const a = day(t, tz), b = day(ref, rtz);
    return a > b ? "+1" : a < b ? "-1" : "";
  };
  const point = (dir: "up" | "down", code: string, time: number, tz: string, delay: number, plus = "") => (
    <span className="pt">
      <DirDot dir={dir} color={col(delay)} />
      <span className="code">{code}</span> <span className="num tm" style={{ color: col(delay) }}>{fmtTime(time, tz)}</span>{plus && <sup>{plus}</sup>}
    </span>
  );
  return (
    <button className={`frow press ${divider ? "div" : ""}`} onClick={onClick}>
      <div className="lead">{customLead ?? lead}</div>
      <div className="body">
        <div className="l1">
          <AirlineBadge code={f.airline} size={17} />
          <span className="sec code">{f.airline} {f.number}</span>
          <span className="st">{status}</span>
        </div>
        <div className="l2"><b>{f.dep.city}</b> <span>to</span> <b>{f.arr.city}</b></div>
        <div className="l3">
          {point("up", f.dep.iata, depTime(f), f.dep.tz, depDelay(f))}
          {point("down", f.arr.iata, arrTime(f), f.arr.tz, arrDelay(f), nextDay(arrTime(f), f.arr.tz, depTime(f), f.dep.tz))}
        </div>
      </div>
    </button>
  );
}

/** Things every screen's header and map controls can open (provided by App). */
export interface Chrome {
  openSettings: () => void;
  openProfileMenu: () => void;
  openAirports: () => void;
  openWeather: () => void;
  share: (text: string) => void;
  mapStyle: "standard" | "muted";
  toggleMapStyle: () => void;
  radar: boolean;
}
export const ChromeCtx = createContext<Chrome | null>(null);
export const useChrome = () => useContext(ChromeCtx)!;

/** Round 44pt glass button used in sheet headers. */
export function RoundButton({ label, onClick, children, className = "" }: { label: string; onClick?: () => void; children: ReactNode; className?: string }) {
  return <button className={`rbtn ${className}`} onClick={onClick} aria-label={label}>{children}</button>;
}

/** The user's avatar: a coloured circle with a person glyph (opens the profile menu). */
export function Avatar({ size = 44, onClick }: { size?: number; onClick?: () => void }) {
  return (
    <button className="avatar" style={{ width: size, height: size }} onClick={onClick} aria-label="Profile">
      <Icon name="person" size={size * 0.5} strokeWidth={2.2} color="#fff" />
    </button>
  );
}

/** Big title on the left; extra buttons, share and the avatar on the right (every tab). */
export function SheetHeader({ title, shareText, extra }: { title: string; shareText?: string; extra?: ReactNode }) {
  const c = useChrome();
  return (
    <div className="sheader">
      <h1>{title}</h1>
      {extra}
      <RoundButton label="Share" onClick={() => c.share(shareText ?? title)}><Share size={20} /></RoundButton>
      <Avatar onClick={c.openProfileMenu} />
    </div>
  );
}

/** Vertical glass capsule over the map: map style, weather layers, then airports (home) or fit route (flight). */
export function MapControls({ onFit, wide, onWide }: { onFit?: () => void; wide: boolean; onWide: () => void }) {
  const c = useChrome();
  return (
    <div className="mapctl">
      <div className="cap">
        <button onClick={c.toggleMapStyle} aria-label="Map style"><Icon name="globe" size={21} strokeWidth={2} /></button>
        <button onClick={c.openWeather} aria-label="Weather layers" className={c.radar ? "on" : ""}><Icon name="cloud" size={21} strokeWidth={2} /></button>
        <button onClick={onWide} aria-label={wide ? "Show the list" : "Bigger map"}><Icon name={wide ? "shrink" : "enlarge"} size={20} strokeWidth={2} /></button>
        {onFit && <button onClick={onFit} aria-label="Fit route"><Locate size={19} /></button>}
      </div>
      {!onFit && <button className="solo" onClick={c.openAirports} aria-label="Airports"><Icon name="tower" size={21} strokeWidth={2} /></button>}
    </div>
  );
}

/** Map behind everything with one white sheet over it that holds the screen's content. */
export function Scaffold({ flights, now, theme, mode = "active", selectedId, onSelect, onFit, children, pinned, footer }: {
  flights: Flight[]; now: number; theme: "light" | "dark"; mode?: "active" | "history"; selectedId?: string | null;
  onSelect?: (id: string) => void; onExpand?: () => void; onFit?: boolean; children: ReactNode; pinned?: ReactNode; footer?: ReactNode;
}) {
  const c = useChrome();
  const [fitKey, setFitKey] = useState(0);
  const scroller = useRef<HTMLDivElement>(null);
  const [full, setFull] = useState(false);
  /** Sheet pushed down so the globe fills the screen. */
  const [wide, setWide] = useState(false);
  // Speed and altitude while the one flight shown is in the air and its position is recent.
  const one = onFit && flights.length === 1 ? flights[0] : undefined, live = one?.live, mi = useAppState().settings.units === "mi";
  const air = !!one && !!live && now - live.at < 20 * 60_000 && ["departed", "enroute"].includes(phase(one, now)) && (live.speedKt !== undefined || live.altitudeFt !== undefined);
  return (
    <div className="screen">
      <div className="map" style={{ height: wide ? 790 : 430 }}>
        <MapView flights={flights} now={now} selectedId={selectedId} bottomInset={wide ? 110 : 70} style={mode} theme={theme} onSelect={onSelect}
          look={c?.mapStyle ?? "standard"} radar={c?.radar ?? false} refit={fitKey} />
      </div>
      <MapControls wide={wide} onWide={() => { setWide(!wide); scroller.current?.scrollTo({ top: 0 }); }} onFit={onFit ? () => { setFitKey((k) => k + 1); scroller.current?.scrollTo({ top: 0, behavior: "smooth" }); } : undefined} />
      {air && <div className="aircapsule">{live!.speedKt !== undefined && <span><Icon name="radar" size={15} /> {Math.round(live!.speedKt * (mi ? 1.15078 : 1.852))} {mi ? "MPH" : "KM/H"}</span>}{live!.altitudeFt !== undefined && <span>↕ {Math.round(mi ? live!.altitudeFt : live!.altitudeFt * 0.3048).toLocaleString("en-AU")} {mi ? "FT" : "M"}</span>}</div>}
      <div className="scroller" ref={scroller} onScroll={(e) => setFull((e.target as HTMLDivElement).scrollTop > (wide ? 650 : 330))}>
        <div className="map-spacer" style={{ height: wide ? 700 : undefined }} />
        <div className={`panel ${full ? "full" : ""}`}>
          {pinned && <div className={`pinned ${full ? "stuck" : ""}`}>{pinned}</div>}
          {children}
        </div>
      </div>
      {footer}
    </div>
  );
}

/** Bottom sheet over the map with a title, optional subtitle and a round close button. */
export function Sheet({ title, subtitle, onClose, children, center = false, trailing, className = "" }: {
  title: ReactNode; subtitle?: ReactNode; onClose: () => void; children: ReactNode; center?: boolean; trailing?: ReactNode; className?: string;
}) {
  return (
    <>
      <div className="sheet-backdrop" onClick={onClose} />
      <div className={`sheet ${className}`}>
        <div className={`sheet-head ${center ? "center" : ""}`}>
          <div className="grow">
            <h2>{title}</h2>
            {subtitle && <div className="sub">{subtitle}</div>}
          </div>
          {trailing ?? <RoundButton label="Close" onClick={onClose}><Close size={15} color="currentColor" /></RoundButton>}
        </div>
        {children}
      </div>
    </>
  );
}

/** Rounded white card with a light border, as used throughout the flight page. */
export function Card({ children, className = "", onClick, style }: { children: ReactNode; className?: string; onClick?: () => void; style?: React.CSSProperties }) {
  return onClick
    ? <button className={`card press ${className}`} onClick={onClick} style={style}>{children}</button>
    : <div className={`card ${className}`} style={style}>{children}</div>;
}

export function SectionTitle({ children, trailing }: { children: ReactNode; trailing?: ReactNode }) {
  return <div className="section"><span>{children}</span>{trailing && <span style={{ textTransform: "none", letterSpacing: 0 }}>{trailing}</span>}</div>;
}

/** "Share" capsule used at the top-right of each stats section. */
export function ShareChip({ onClick }: { onClick: () => void }) {
  return <button className="sharechip" onClick={onClick}><Share size={14} /> Share</button>;
}
