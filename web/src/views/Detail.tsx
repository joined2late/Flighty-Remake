import { useEffect, useState } from "react";
import type { Flight, Settings } from "../lib/types";
import {
  airlineName, arrDelay, arrTime, delayText, delayTone, depDelay, depTime, fmtDate, fmtDistance, fmtDuration, fmtTime,
  headline, phase, phaseLabel, planePosition, progress, toneColor,
} from "../lib/flight";
import { demoInbound, statusLine, timeline, timeZoneChange } from "../lib/extras";
import { appleMapsAirport, appleMapsDirections, appleMapsPoint } from "../lib/appleMaps";
import { actions } from "../lib/store";
import { AirlineBadge } from "../components/AirlineBadge";
import { Pill, Scaffold, SectionTitle, Switch, Track, tint } from "../components/UI";
import { Icon, MapPin, Share } from "../components/Icons";

interface Weather { temp: number; code: number }

const weatherCache = new Map<string, Weather>();
async function weatherAt(lat: number, lon: number): Promise<Weather | null> {
  const key = `${lat.toFixed(2)},${lon.toFixed(2)}`;
  if (weatherCache.has(key)) return weatherCache.get(key)!;
  try {
    const r = await fetch(`https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&current=temperature_2m,weather_code`);
    const j = await r.json();
    const w = { temp: j.current.temperature_2m, code: j.current.weather_code };
    weatherCache.set(key, w);
    return w;
  } catch {
    return null;
  }
}
const weatherIcon = (c: number) => (c === 0 ? "sun" : c <= 2 ? "cloudSun" : c === 3 ? "cloud" : c <= 48 ? "fog" : c <= 67 ? "rain" : c <= 77 ? "snow" : c <= 82 ? "rain" : "storm");
const weatherText = (c: number) => (c === 0 ? "Clear" : c <= 2 ? "Partly cloudy" : c === 3 ? "Overcast" : c <= 48 ? "Fog" : c <= 67 ? "Rain" : c <= 77 ? "Snow" : c <= 82 ? "Showers" : "Thunderstorms");

export function Detail({ f, now, settings, theme, readOnly, onBack, onExpand, toast }: {
  f: Flight; now: number; settings: Settings; theme: "light" | "dark"; readOnly?: boolean;
  onBack: () => void; onExpand: () => void; toast: (m: string) => void;
}) {
  const [weather, setWeather] = useState<Weather | null>(null);
  const [inbound, setInbound] = useState<Flight | null | undefined>(undefined);
  useEffect(() => {
    weatherAt(f.arr.lat, f.arr.lon).then(setWeather);
    setInbound(undefined);
  }, [f.id]);

  const p = phase(f, now);
  const h = headline(f, now);
  const c = tint(h.tone);
  const flying = p === "enroute" || p === "departed";
  const t = progress(f, now);
  const pos = planePosition(f, now);
  const units = settings.units;
  const km = f.distanceKm ?? 0;
  const temp = weather ? (units === "mi" ? `${Math.round(weather.temp * 9 / 5 + 32)}°F` : `${Math.round(weather.temp)}°C`) : "";
  const model = f.aircraftModel?.match(/(A\d{3}|7\d7|E\d{3})/i)?.[1] ?? f.aircraftModel?.split(" ").pop() ?? "—";

  const side = (kind: string, code: string, city: string, time: number, sched: number, tz: string, delay: number, l1: string, l2: string) => {
    const tc = toneColor[delayTone(delay)];
    return (
      <div className="tile">
        <div className="k">{kind}</div>
        <div className="code">{code}</div>
        <div className="sec" style={{ fontSize: 13 }}>{city}</div>
        <div className="t num" style={{ color: tc }}>{fmtTime(time, tz)}</div>
        <div style={{ fontSize: 12, fontWeight: 500, color: tc }}>{delayText(delay)}{Math.abs(delay) >= 2 ? ` · was ${fmtTime(sched, tz)}` : ""}</div>
        <hr />
        <div style={{ fontSize: 15, fontWeight: 600 }}>{l1}</div>
        <div className="sec" style={{ fontSize: 13 }}>{l2}</div>
      </div>
    );
  };

  const share = async () => {
    const text = `${f.airline} ${f.number} ${f.dep.iata}→${f.arr.iata}: ${h.title}.`;
    try {
      if (navigator.share) await navigator.share({ title: `${f.airline} ${f.number}`, text });
      else { await navigator.clipboard.writeText(text); toast("Copied to clipboard"); }
    } catch { /* dismissed */ }
  };

  return (
    <>
      <div className="topbar">
        <button className="gbtn glass" onClick={onBack} aria-label="Back"><Icon name="back" size={20} strokeWidth={2.4} /></button>
        <button className="gbtn glass" onClick={share} aria-label="Share"><Share size={19} /></button>
      </div>
      <Scaffold flights={[f]} now={now} theme={theme} selectedId={f.id} onExpand={onExpand}>
        <div className="list">
          <div className="tile">
            <div className="d-head">
              <AirlineBadge code={f.airline} size={44} />
              <div style={{ flex: 1 }}>
                <div style={{ font: "600 24px var(--rounded)" }}>{f.airline} {f.number}</div>
                <div className="sec" style={{ fontSize: 15 }}>{airlineName(f)} · {fmtDate(f.depSched, f.dep.tz, { weekday: "long", day: "numeric", month: "short" })}</div>
              </div>
              <Pill text={phaseLabel(f, now)} tone={h.tone} />
            </div>
            <div className="big num" style={{ color: c, marginTop: 14 }}>{h.title}</div>
            <div className="sec" style={{ fontSize: 15 }}>
              {p === "landed" ? delayText(arrDelay(f)) : delayText(depDelay(f))} · {flying ? `${fmtDistance(km * (1 - t), units)} to go` : `${fmtDuration(arrTime(f) - depTime(f))} flight`}
            </div>
            <div style={{ fontSize: 15, fontWeight: 500, marginTop: 4 }}>{statusLine(f, now)}</div>
            <div style={{ display: "flex", alignItems: "center", gap: 10, marginTop: 12, fontSize: 13, fontWeight: 600 }} className="sec">
              <span>{f.dep.iata}</span><div style={{ flex: 1 }}><Track value={t} color={c} plane /></div><span>{f.arr.iata}</span>
            </div>
          </div>

          <div className="board">
            {side(p === "scheduled" || p === "boarding" ? "DEPARTS" : "DEPARTED", f.dep.iata, f.dep.city, depTime(f), f.depSched, f.dep.tz, depDelay(f),
              f.depTerminal ? `Terminal ${f.depTerminal}` : "Terminal —", f.depGate ? `Gate ${f.depGate}` : "Gate not yet assigned")}
            {side(p === "landed" ? "ARRIVED" : "ARRIVES", f.arr.iata, f.arr.city, arrTime(f), f.arrSched, f.arr.tz, arrDelay(f),
              f.arrTerminal ? `Terminal ${f.arrTerminal}` : "Terminal —",
              [f.arrGate && `Gate ${f.arrGate}`, f.baggage && `Belt ${f.baggage}`].filter(Boolean).join(" · ") || "Gate not yet assigned")}
          </div>

          <div className="tiles">
            <div className="tile"><div className="k">Seat</div><div className="v">{f.seat || "—"}</div></div>
            <div className="tile"><div className="k">Aircraft</div><div className="v">{model}</div></div>
            <div className="tile"><div className="k">{flying ? "Altitude" : "Flight time"}</div><div className="v">{flying ? (f.live?.altitudeFt ? `${Math.round(f.live.altitudeFt / 1000)}k ft` : "Cruise") : fmtDuration(arrTime(f) - depTime(f))}</div></div>
          </div>

          {p === "landed" && now - arrTime(f) < 6 * 3600_000 && (
            <div className="tile" style={{ display: "flex", gap: 14, alignItems: "center", background: "color-mix(in srgb, var(--green) 12%, transparent)" }}>
              <Icon name="bag" size={28} color="var(--green)" />
              <div>
                <div style={{ fontWeight: 600 }}>Arrived in {f.arr.city}</div>
                <div className="sec" style={{ fontSize: 15 }}>{[f.arrTerminal && `Terminal ${f.arrTerminal}`, f.arrGate && `Gate ${f.arrGate}`, f.baggage && `Bags at belt ${f.baggage}`].filter(Boolean).join(" · ") || "Baggage belt not announced yet"}</div>
              </div>
            </div>
          )}

          <div className="tile" style={{ display: "flex", gap: 14, alignItems: "center" }}>
            <Icon name={weather ? weatherIcon(weather.code) : "cloud"} size={30} color="var(--cyan, #64D2FF)" />
            <div style={{ flex: 1 }}>
              <div style={{ fontWeight: 600, fontSize: 15 }}>In {f.arr.city}</div>
              <div className="sec" style={{ fontSize: 13 }}>{weather ? `${temp} · ${weatherText(weather.code)}` : "Loading weather…"}</div>
            </div>
            <div style={{ textAlign: "right" }}>
              <div className="num" style={{ fontWeight: 600, fontSize: 15 }}>{fmtTime(now, f.arr.tz)}</div>
              <div className="sec" style={{ fontSize: 12 }}>{timeZoneChange(f)}</div>
            </div>
          </div>
        </div>

        <SectionTitle>Inbound plane</SectionTitle>
        <div className="tile">
          {inbound === undefined ? (
            <button style={{ color: "var(--blue)", fontWeight: 500 }} onClick={() => setInbound(demoInbound(f))}><span style={{ display: "inline-flex", alignItems: "center", gap: 8 }}><Icon name="radar" size={17} /> Find the plane flying in for this flight</span></button>
          ) : inbound ? (
            <>
              <div style={{ fontWeight: 600, fontSize: 15 }}>{inbound.airline} {inbound.number} from {inbound.dep.city}</div>
              <div className="sec" style={{ fontSize: 13 }}>{phaseLabel(inbound, now)} · arrives {fmtTime(arrTime(inbound), inbound.arr.tz)} · {delayText(arrDelay(inbound))}</div>
              <div className="sec" style={{ fontSize: 13, marginTop: 6 }}>{fmtDuration(depTime(f) - arrTime(inbound))} between its arrival and your departure.</div>
            </>
          ) : (
            <span className="sec">Inbound flight not found.</span>
          )}
        </div>

        <SectionTitle trailing="Local times">Timeline</SectionTitle>
        <div className="tile">
          {timeline(f).map((e, i, all) => {
            const past = e.time <= now;
            return (
              <div className="tl" key={e.title}>
                <div className="rail">
                  <div className={`dot ${past ? "past" : ""}`}><Icon name={e.icon} size={16} strokeWidth={2} /></div>
                  {i < all.length - 1 && <div className={`line ${past ? "past" : ""}`} />}
                </div>
                <div className="body">
                  <div style={{ fontWeight: 600, fontSize: 15, color: past ? undefined : "var(--sec)" }}>{e.title}</div>
                  {e.detail && <div className="sec" style={{ fontSize: 12 }}>{e.detail}</div>}
                </div>
                <div className="t num" style={{ color: past ? undefined : "var(--sec)" }}>{e.estimate ? "~" : ""}{fmtTime(e.time, e.tz)}</div>
              </div>
            );
          })}
        </div>

        {!readOnly && (
          <>
            <SectionTitle>Live Activity</SectionTitle>
            <div className="tile rows">
              <div className="row"><span className="grow">Lock Screen & Dynamic Island</span><Switch on={f.liveActivity !== false} onChange={(v) => actions.updateFlight(f.id, { liveActivity: v })} /></div>
            </div>
          </>
        )}

        <SectionTitle>Apple Maps</SectionTitle>
        <div className="tile rows">
          <a className="row" href={appleMapsAirport(f.dep)} target="_blank" rel="noreferrer"><span className="grow" style={{ display: "flex", alignItems: "center", gap: 10 }}><Icon name="building" size={18} color="var(--blue)" />{f.dep.city} airport</span><span className="sec" style={{ display: "grid" }}><Icon name="external" size={14} /></span></a>
          <a className="row" href={appleMapsAirport(f.arr)} target="_blank" rel="noreferrer"><span className="grow" style={{ display: "flex", alignItems: "center", gap: 10 }}><Icon name="building" size={18} color="var(--blue)" />{f.arr.city} airport</span><span className="sec" style={{ display: "grid" }}><Icon name="external" size={14} /></span></a>
          <a className="row" href={appleMapsDirections(f.dep)} target="_blank" rel="noreferrer"><span className="grow" style={{ display: "flex", alignItems: "center", gap: 10 }}><Icon name="car" size={18} color="var(--blue)" />Directions to {f.dep.iata}</span><span className="sec" style={{ display: "grid" }}><Icon name="external" size={14} /></span></a>
          {flying && <a className="row" href={appleMapsPoint(pos.lat, pos.lon, `${f.airline} ${f.number}`)} target="_blank" rel="noreferrer"><span className="grow" style={{ display: "flex", alignItems: "center", gap: 10 }}><MapPin size={17} color="var(--blue)" />Plane's position</span><span className="sec" style={{ display: "grid" }}><Icon name="external" size={14} /></span></a>}
        </div>

        {!readOnly && (
          <>
            <SectionTitle>Your trip</SectionTitle>
            <div className="tile rows">
              <label className="row"><span className="grow">Seat</span><input defaultValue={f.seat ?? ""} placeholder="Add" onBlur={(e) => actions.updateFlight(f.id, { seat: e.target.value.trim() || undefined })} /></label>
              <label className="row"><span className="grow">Booking</span><input defaultValue={f.booking ?? ""} placeholder="Add" onBlur={(e) => actions.updateFlight(f.id, { booking: e.target.value.trim().toUpperCase() || undefined })} /></label>
              <div className="row"><span className="grow">Notifications</span><Switch on={!!f.notify} onChange={(v) => actions.updateFlight(f.id, { notify: v })} /></div>
            </div>
          </>
        )}

        <SectionTitle>Aircraft</SectionTitle>
        <div className="tile rows">
          <div className="row"><span className="grow">Type</span><span className="val">{f.aircraftModel ?? "Unknown"}</span></div>
          <div className="row"><span className="grow">Registration</span><span className="val">{f.aircraftReg ?? "—"}</span></div>
          <div className="row"><span className="grow">Distance</span><span className="val">{fmtDistance(km, units)}</span></div>
          <div className="row"><span className="grow">Data</span><span className="val">Demo</span></div>
        </div>

        {!readOnly && (
          <div style={{ display: "flex", gap: 10, marginTop: 16 }}>
            <button className="btn glass" style={{ flex: 1 }} onClick={() => toast("Added to calendar (demo)")}><span style={{ display: "inline-flex", alignItems: "center", gap: 8 }}><Icon name="calendar" size={18} /> Calendar</span></button>
            <button className="btn glass" style={{ flex: 1, color: "var(--red)" }} onClick={() => { actions.removeFlight(f.id); onBack(); toast("Flight removed"); }}>Remove</button>
          </div>
        )}
      </Scaffold>
    </>
  );
}
