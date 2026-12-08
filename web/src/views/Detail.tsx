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
import { AircraftArt } from "../components/AircraftArt";
import { airlineFor as airlineInfo } from "../data/airlines";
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

const cleanCode = (s: string) => s.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 12);

export function Detail({ f, now, settings, theme, readOnly, onBack, onExpand, toast }: {
  f: Flight; now: number; settings: Settings; theme: "light" | "dark"; readOnly?: boolean;
  onBack: () => void; onExpand: () => void; toast: (m: string) => void;
}) {
  const [weather, setWeather] = useState<Weather | null>(null);
  const [inbound, setInbound] = useState<Flight | null | undefined>(undefined);
  const [ap, setAp] = useState<Flight["dep"] | null>(null);
  const [apWeather, setApWeather] = useState<Weather | null | undefined>(undefined);
  useEffect(() => {
    if (!ap) return;
    setApWeather(undefined);
    weatherAt(ap.lat, ap.lon).then(setApWeather);
  }, [ap]);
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

  const block = (arriving: boolean, pl: Flight["dep"], time: number, sched: number, delay: number, terminal?: string, gate?: string, belt?: string) => {
    const bad = p === "cancelled";
    const tc = bad ? "var(--red)" : toneColor[delayTone(delay)];
    const word = bad ? "Cancelled" : delay <= -2 ? `${fmtDuration(-delay * 60_000)} Early` : delay < 2 ? "On Time" : `${fmtDuration(delay * 60_000)} Late`;
    const left = time - now;
    const count = arriving ? (left > 0 ? `Arrives in ${fmtDuration(left)}` : `${fmtDuration(-left)} ago`) : (left > 0 ? `Departs in ${fmtDuration(left)}` : `${fmtDuration(-left)} ago`);
    return (
      <div className="tblock">
        <button className="ap aplink" onClick={() => setAp(pl)}><span className={`arrow ${arriving ? "down" : "up"}`}><Icon name="external" size={10} strokeWidth={3} color="#fff" /></span>{pl.iata} • {pl.name}<span className="ter" style={{ marginLeft: 4 }}>›</span></button>
        <div className="row2">
          <div style={{ minWidth: 0 }}>
            <div><span className="t num" style={{ color: tc }}>{fmtTime(time, pl.tz)}</span>{Math.abs(delay) >= 2 && <s className="sec was">{fmtTime(sched, pl.tz)}</s>}</div>
            <div className="sub"><span style={{ color: tc, fontWeight: 500 }}>{word}</span><span className="sec"> • {count}</span></div>
          </div>
          <div className="pills">
            <div style={{ display: "flex", gap: 6 }}>
              {belt && <span className="ypill"><Icon name="bag" size={15} strokeWidth={2.4} />{belt}</span>}
              {gate && <span className="ypill"><span style={{ display: "grid", transform: arriving ? "rotate(90deg)" : undefined }}><Icon name="external" size={13} strokeWidth={3} /></span>{gate}</span>}
            </div>
            <div className="sec" style={{ fontSize: 12 }}>{terminal ? (/terminal/i.test(terminal) ? terminal : `Terminal ${terminal}`) : gate ? "" : "Gate not set"}</div>
          </div>
        </div>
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
          <div className="tile dcard">
            <div className="d-head">
              <AirlineBadge code={f.airline} size={36} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <div className="sec caps">{f.airline} {f.number} • {fmtDate(f.depSched, f.dep.tz, { weekday: "short", day: "numeric", month: "short" })}</div>
                <div className="d-title">{f.dep.city} to {f.arr.city}</div>
              </div>
            </div>
            <div className="chips">
              <button className="chip glass" onClick={share}><Share size={14} /> Share</button>
              <button className="chip glass" onClick={onExpand}><Icon name="map" size={15} /> Map</button>
              <button className="chip glass" onClick={() => window.open(`https://maps.apple.com/?daddr=${f.dep.lat},${f.dep.lon}`, "_blank")}><Icon name="car" size={15} /> Directions</button>
            </div>
            {h.tone === "red" || h.tone === "orange" ? (
              <div className="band" style={{ background: `color-mix(in srgb, ${c} 16%, transparent)`, color: c }}>
                <b className="num">{h.title}</b>
                <div>{statusLine(f, now)}</div>
              </div>
            ) : (
              <div className="band plain">
                <b className="num">{h.title}</b>
                <div className="sec">{statusLine(f, now)}</div>
              </div>
            )}
            <div className="d-body">
              {block(false, f.dep, depTime(f), f.depSched, depDelay(f), f.depTerminal, f.depGate, undefined)}
              <div className="mid sec"><Icon name="clock" size={14} /> {fmtDuration(arrTime(f) - depTime(f))} • {fmtDistance(km, units)}<span className="rule" /></div>
              {block(true, f.arr, arrTime(f), f.arrSched, arrDelay(f), f.arrTerminal, f.arrGate, f.baggage)}
              <div style={{ marginTop: 12 }}><Track value={t} color={c} plane={flying} /></div>
            </div>
          </div>

          {!readOnly && (
            <div className="tile booking">
              <Icon name="wallet" size={22} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <div className="sec" style={{ fontSize: 12, fontWeight: 600 }}>Booking Code</div>
                <input className="bcode" defaultValue={f.booking ?? ""} key={f.booking ?? ""} placeholder="Tap to Edit"
                  onBlur={(e) => actions.updateFlight(f.id, { booking: cleanCode(e.target.value) || undefined })} />
              </div>
              <button className="paste" onClick={async () => {
                try { const t = cleanCode(await navigator.clipboard.readText()); if (t) actions.updateFlight(f.id, { booking: t }); else toast("Clipboard has no booking code"); }
                catch { toast("Clipboard not available"); }
              }}>PASTE</button>
            </div>
          )}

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

        <SectionTitle>Where's My Plane?</SectionTitle>
        <div className="tile">
          <div className="plane-hero">
            <AircraftArt model={f.aircraftModel} tail={airlineInfo(f.airline).color} width={300} />
          </div>
          <div style={{ fontWeight: 600, marginTop: 6 }}>{f.aircraftModel ?? "Aircraft not assigned yet"}</div>
          <div className="sec" style={{ fontSize: 13, marginBottom: 10 }}>{f.aircraftReg ? `Registration ${f.aircraftReg}` : "Registration not known yet"}</div>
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
      {ap && (() => {
        const delay = f.dep.iata === ap.iata ? depDelay(f) : arrDelay(f);
        const tone = delayTone(delay);
        const t = apWeather ? (units === "mi" ? `${Math.round(apWeather.temp * 9 / 5 + 32)}°F` : `${Math.round(apWeather.temp)}°C`) : "";
        return (
          <>
            <div className="sheet-backdrop" onClick={() => setAp(null)} />
            <div className="sheet">
              <div className="bar"><span /><h2>Airport</h2><button className="gbtn glass" style={{ width: 36, height: 36 }} onClick={() => setAp(null)} aria-label="Close"><Icon name="check" size={17} strokeWidth={2.6} /></button></div>
              <div style={{ display: "flex", gap: 8 }}>
                <span className="chip glass apchip">{ap.iata}</span>
                <span className="chip glass apchip num">{fmtTime(now, ap.tz)}</span>
              </div>
              <h2 style={{ margin: "10px 0 2px", fontSize: 24 }}>{ap.name}</h2>
              <div className="sec caps" style={{ fontSize: 12, fontWeight: 600 }}>{ap.city}</div>
              <div className="list" style={{ marginTop: 14 }}>
                <div className="tile" style={{ display: "flex", alignItems: "center", gap: 8, fontWeight: 600 }}>
                  <span style={{ width: 9, height: 9, borderRadius: 5, background: toneColor[tone] }} />
                  {tone === "red" ? "Major delays on your flight here" : tone === "orange" ? "Some delay on your flight here" : "Your flight here is on time"}
                </div>
                <div className="tile" style={{ display: "flex", alignItems: "center", gap: 14 }}>
                  <Icon name={apWeather ? weatherIcon(apWeather.code) : "cloud"} size={28} />
                  <div><div className="sec" style={{ fontSize: 12, fontWeight: 600 }}>Weather now</div><b>{apWeather ? `${t} · ${weatherText(apWeather.code)}` : apWeather === null ? "Weather unavailable" : "Loading…"}</b></div>
                </div>
                <a className="tile" href={`https://maps.apple.com/?q=${encodeURIComponent(ap.name + " Airport")}&ll=${ap.lat},${ap.lon}`} target="_blank" rel="noreferrer" style={{ display: "flex", gap: 12, alignItems: "center", color: "inherit", textDecoration: "none" }}>
                  <Icon name="map" size={18} color="var(--blue)" /> Open {ap.iata} in Apple Maps
                </a>
              </div>
              <div className="sec" style={{ fontSize: 12, marginTop: 10 }}>Delay information comes from your tracked flight, not from the airport itself.</div>
            </div>
          </>
        );
      })()}
    </>
  );
}
