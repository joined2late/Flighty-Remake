import { useState, type ReactNode } from "react";
import type { Flight, Settings } from "../lib/types";
import { actions, isActive, useAppState } from "../lib/store";
import { hasAnyKey, keyIn, setKey, setUsed, SPACES, spaceState, used, type Space } from "../lib/api";
import { AirportStatus, IconTile } from "./Parts";
import { arrDelay, depDelay, delayTone, fmtTime, toneColor } from "../lib/flight";
import { airportFor, findAirports, regionOf, REGIONS, type Airport } from "../data/airports";
import { AirportCard } from "./Airport";
import { Sheet, Switch } from "../components/UI";
import { ImportFlights } from "./More";
import { Chevron, Icon } from "../components/Icons";

/** Settings: grouped list with icons and chevrons (Alerts, Extensions, Customize, Manage, Help, Developer). */
export function Prefs({ settings, onClose, onPreview, toast }: { settings: Settings; onClose: () => void; onPreview: () => void; toast: (m: string) => void }) {
  const [open, setOpen] = useState<string | null>(null);
  const item = (key: string, icon: string, label: string, right?: ReactNode, onClick?: () => void, sub?: ReactNode) => (
    <div key={key}>
      <button className="it" onClick={onClick ?? (() => setOpen(open === key ? null : key))}>
        <span className="ic"><Icon name={icon} size={24} /></span>{label}
        <span className="r">{right}<span style={{ display: "grid", transform: open === key && sub ? "rotate(90deg)" : undefined, color: "var(--ter)" }}><Chevron size={12} /></span></span>
      </button>
      {open === key && sub && <div className="sub2">{sub}</div>}
    </div>
  );
  const seg = <K extends string>(value: K, opts: [K, string][], set: (k: K) => void) => (
    <div className="optchips" style={{ marginTop: 0 }}>{opts.map(([k, l]) => <button key={k} className={value === k ? "on" : ""} onClick={() => set(k)}>{l}</button>)}</div>
  );
  const themeName = { system: "System", light: "Light", dark: "Dark" }[settings.theme];
  return (
    <Sheet title="Settings" center onClose={onClose}>
      <div className="slist">
        <div className="cap2">PROFILE</div>
        {item("pr1", "person", "Your Name", settings.name || "Not set", undefined, <div className="bfield"><input style={{ textTransform: "none", fontSize: 17 }} value={settings.name ?? ""} maxLength={40} onChange={(e) => actions.setSettings({ name: e.target.value })} placeholder="Shown on flights you share" /></div>)}

        <div className="cap2">ALERTS</div>
        {item("al1", "bell", "My Flights", "Per flight", undefined, <>
          <span className="sec">Turn alerts on or off for each flight from its ··· menu. This website can only alert you while it is open; the iPhone app also checks in the background.</span>
          <div className="optchips"><button onClick={() => { if ("Notification" in window) Notification.requestPermission().then((r) => toast(r === "granted" ? "Browser alerts on" : "Browser alerts are blocked")); else toast("This browser has no alerts"); }}>Allow Browser Alerts</button></div>
        </>)}
        {item("al2", "friendsPlane", "Friends' Flights", "Basics", undefined, <span className="sec">While this page is open, you get an alert when a friend's gate, times or status change.</span>)}
        {item("al3", "star", "Favourite Airports", settings.favAlerts ? "On" : "Off", undefined, <>
          <span className="sec">Once a day, in daytime there, each favourite airport is checked for delays and cancellations. It stops by itself when free lookups run low, so your own flights keep updating.</span>
          {seg(settings.favAlerts ? "on" : "off", [["on", "On"], ["off", "Off"]], (v) => actions.setSettings({ favAlerts: v === "on" }))}
        </>)}

        <div className="cap2">EXTENSIONS</div>
        {item("ex1", "liveActivity", "Live Activities", undefined, onPreview)}
        {item("ex2", "lockscreen", "Lock Screen Widgets", undefined, onPreview)}
        {item("ex3", "widget", "Home Screen Widgets", undefined, onPreview)}

        <div className="cap2">CUSTOMIZE</div>
        {item("cu1", "appIcon", "Appearance", themeName, undefined, seg(settings.theme, [["system", "System"], ["light", "Light"], ["dark", "Dark"]], (t) => actions.setSettings({ theme: t })))}
        {item("cu2", "units", "Units", settings.units === "km" ? "Metric" : "Imperial", undefined, seg(settings.units, [["km", "Metric (km, °C)"], ["mi", "Imperial (mi, °F)"]], (u) => actions.setSettings({ units: u })))}

        <div className="cap2">MANAGE</div>
        {item("ma0", "note", "Import and Export", undefined, undefined, <ImportFlights toast={toast} />)}
        {item("ma1", "download", "Load Sample Flights", undefined, () => { if (confirm("Replace your flights and friends in this browser with sample flights?")) { actions.resetDemo(); toast("Sample flights loaded"); onClose(); } })}
        {item("ma2", "trash", "Remove All Flights", undefined, () => { if (confirm("Remove all your flights and friends from this browser?")) { actions.clearAll(); toast("All flights and friends removed"); onClose(); } })}

        <div className="cap2">HELP</div>
        {item("he1", "question", "About This Demo", undefined, undefined, <span className="sec">Your flights are saved in this browser only. Flight data comes from AeroDataBox or AviationStack with your own free key, known routes from adsb.lol, weather from Open-Meteo and radar from RainViewer. The offline map outlines are from Natural Earth. Aircraft images are rendered from FlightGear and Flightradar24 3D models (GPL-2.0). Sample flights are made up and never use a key.</span>)}

        <div className="cap2">DEVELOPER</div>
        <div className="it" style={{ cursor: "default" }}><span className="ic"><Icon name="code" size={24} /></span>Developer Mode<span className="r"><Switch on={!!settings.developer} onChange={(v) => actions.setSettings({ developer: v })} /></span></div>
        {settings.developer && <ApiKeys />}
        <div className="foot">Window Seat</div>
      </div>
    </Sheet>
  );
}

/** The main key and three backup spaces, with the estimate of what is used. Keys stay in this browser and go only to their own provider. */
function ApiKeys() {
  const [, redraw] = useState(0);
  const color = { "in use": "var(--green)", ready: "var(--blue)", "used up": "var(--orange)", empty: "var(--sec)" };
  return (
    <div style={{ padding: "16px 0 4px" }}>
      {(Object.keys(SPACES) as Space[]).map((s) => {
        const x = SPACES[s], state = spaceState(s), n = used(s);
        const word = { "in use": "In use", ready: "Ready as a backup", "used up": x.monthly ? "Used up until next month" : "Used up", empty: s === "aerodatabox" ? "No key" : "Empty" }[state];
        return (
          <div key={s} className="space">
            <div className="gk">
              <IconTile name={s === "aerodatabox" ? "bolt" : "swap"} color={color[state]} />
              <div style={{ flex: 1 }}><b>{x.name}</b><span>{x.place} • <i style={{ color: color[state], fontStyle: "normal", fontWeight: 700 }}>{word}</i></span></div>
            </div>
            <div className="bfield" style={{ marginTop: 12 }}>
              <Icon name="key" size={20} color="var(--sec)" />
              <input type="password" autoComplete="off" spellCheck={false} style={{ textTransform: "none", fontSize: 17 }} aria-label={`${x.name} key`}
                value={keyIn(s)} onChange={(e) => { setKey(s, e.target.value); redraw((v) => v + 1); }} placeholder="Paste your free key" />
            </div>
            {state !== "empty" && <>
              <div className="meter"><i style={{ width: `${Math.min(100, (n / x.limit) * 100)}%`, background: color[state] }} /></div>
              <div className="sec" style={{ fontSize: 13, marginTop: 6 }}>About {n} of {x.limit} used {x.monthly ? "this month" : "in total"}
                {!x.monthly && n > 0 && <> • <button style={{ color: "var(--blue)" }} onClick={() => { setUsed(s, 0); redraw((v) => v + 1); }}>Start counting again</button></>}</div>
            </>}
            <div className="sec" style={{ fontSize: 14, marginTop: 8 }}>{x.detail} <a href={x.signup} target="_blank" rel="noreferrer" style={{ color: "var(--blue)" }}>Get a free key</a></div>
          </div>
        );
      })}
      <div className="sec" style={{ fontSize: 14 }}>
        {hasAnyKey() ? "" : "Without a key, search shows a flight's real route but not its times. "}
        Keys are saved in this browser only and sent only to their provider.
      </div>
    </div>
  );
}

/** Weather Layers: radar from RainViewer (free) or none. */
export function WeatherLayers({ radar, onChange, onClose }: { radar: boolean; onChange: (v: boolean) => void; onClose: () => void }) {
  const row = (on: boolean, title: string, sub: string, cls: string, v: boolean) => (
    <button className="wl" onClick={() => onChange(v)}>
      <span className={`th ${cls}`} />
      <div><b>{title}</b><span>{sub}</span></div>
      <span className={`radio ${on ? "on" : ""}`}>{on && <Icon name="check" size={16} strokeWidth={3} />}</span>
    </button>
  );
  return (
    <Sheet title="Weather Layers" subtitle="See rain and snow on every map. The radar refreshes each time you turn it on." onClose={onClose} className="half small">
      {row(radar, "Precipitation Radar", "Worldwide radar, updated every 10 minutes", "radar", true)}
      {row(!radar, "None", "Map only", "", false)}
    </Sheet>
  );
}

/** Airports from your active flights, with how your flights there are doing. */
export function Airports({ flights, now, onClose, onOpen }: { flights: Flight[]; now: number; onClose: () => void; onOpen: (id: string) => void }) {
  const [region, setRegion] = useState("All");
  const [q, setQ] = useState("");
  const [card, setCard] = useState<Airport | null>(null);
  const stars = (useAppState().settings.favourites ?? []).map((k) => airportFor(k)).filter((a): a is Airport => !!a && (region === "All" || regionOf(a.iata) === region));
  const small = (a: Airport) => (
    <button key={a.iata} className="arow" onClick={() => setCard(a)}>
      <b style={{ width: 48, flex: "none", textAlign: "left" }}>{a.iata}</b>
      <span className="t"><b>{a.name}</b><span>{a.city} • {fmtTime(now, a.tz)}</span></span>
    </button>
  );
  const active = flights.filter((f) => isActive(f, now));
  const byAirport = new Map<string, { f: Flight; delay: number }[]>();
  active.forEach((f) => {
    byAirport.set(f.dep.iata, [...(byAirport.get(f.dep.iata) ?? []), { f, delay: depDelay(f) }]);
    byAirport.set(f.arr.iata, [...(byAirport.get(f.arr.iata) ?? []), { f, delay: arrDelay(f) }]);
  });
  const rows = [...byAirport.entries()].filter(([k]) => region === "All" || regionOf(k) === region);
  const issues = rows.filter(([, v]) => v.some((x) => x.delay >= 15));
  const ok = rows.filter(([, v]) => !v.some((x) => x.delay >= 15));
  const row = ([code, v]: [string, { f: Flight; delay: number }[]]) => {
    const worst = Math.max(...v.map((x) => x.delay));
    const tone = delayTone(worst);
    const ap = airportFor(code);
    return (
      <button key={code} className="apr" onClick={() => onOpen(v[0].f.id)}>
        <div className="lft"><span className="halo" style={{ background: `color-mix(in srgb, ${toneColor[tone]} 22%, transparent)` }}><i style={{ background: toneColor[tone] }} /></span>{code}</div>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div className="nm">{ap?.name ?? code}</div>
          {worst >= 15 && <div className="iss" style={{ color: toneColor[tone] }}>{worst >= 45 ? "Long delay on your flight" : "Delay on your flight"}</div>}
          <div className="g3">
            <div><span>YOUR FLIGHTS</span>{v.length}</div>
            <div><span>WORST DELAY</span>{worst >= 2 ? `${worst}m` : "0m"}</div>
            <div><span>CITY</span>{ap?.city ?? ""}</div>
          </div>
        </div>
      </button>
    );
  };
  return (
    <Sheet title="Airports" onClose={onClose}>
      <div className="bfield" style={{ marginBottom: 12 }}><input style={{ textTransform: "none", fontSize: 17 }} value={q} onChange={(e) => setQ(e.target.value)} placeholder="City, airport or code" aria-label="Search airports" /></div>
      {q.trim().length > 1 ? findAirports(q.trim(), 12).map(small) : <>
      <div className="filterrow">
        {["All", ...REGIONS].map((r) => <button key={r} className={region === r ? "on" : ""} onClick={() => setRegion(r)}>{r}</button>)}
      </div>
      <div className="apsec">Favourites</div>
      {stars.length ? stars.map(small) : <div className="apsub">Search for an airport, then tap its star to keep it here.</div>}
      {rows.length === 0 && <div className="empty" style={{ paddingTop: 60 }}><b>No Airports Yet</b><span>Airports from your upcoming flights appear here.</span></div>}
      {issues.length > 0 && <><div className="apsec">Delays</div><div className="apsub">Airports where one of your flights is late</div>{issues.map(row)}</>}
      {ok.length > 0 && <><div className="apsec">For You</div><div className="apsub">Airports from your active flights</div>{ok.map(row)}</>}
      {rows.length > 0 && <><div className="apsec">Airport Delays</div><div className="apsub">Every flight at your airports, from AeroDataBox</div><div className="stack">{rows.map(([k]) => { const a = airportFor(k); return a && <AirportStatus key={k} pl={a} arriving={false} delay={0} live onOpen={() => setCard(a)} />; })}</div></>}
      </>}
      {card && <AirportCard ap={card} now={now} onClose={() => setCard(null)} />}
    </Sheet>
  );
}
