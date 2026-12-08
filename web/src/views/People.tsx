import { useState } from "react";
import type { Flight, Friend, Settings } from "../lib/types";
import { arrTime, depTime, fmtDistance, fmtDuration, headline, phase, progress, toneColor, flightCode } from "../lib/flight";
import { airlineFor, parseFlightNumber } from "../data/airlines";
import { demoSearch, localDate } from "../lib/demo";
import { actions } from "../lib/store";
import { AirlineBadge } from "../components/AirlineBadge";
import { Scaffold, SectionTitle, Track } from "../components/UI";
import { AircraftArt } from "../components/AircraftArt";
import { Icon, Plane } from "../components/Icons";

const initials = (n: string) => n.split(/\s+/).map((w) => w[0]).join("").slice(0, 2).toUpperCase();

export function Friends({ friends, now, theme, onOpen, onExpand }: {
  friends: Friend[]; now: number; theme: "light" | "dark"; onOpen: (friendId: string) => void; onExpand: () => void;
}) {
  const [adding, setAdding] = useState(false);
  const [name, setName] = useState("");
  const [flight, setFlight] = useState("");
  const [sel, setSel] = useState<string | null>(null);
  const shown = friends.filter((f) => !sel || f.id === sel);
  const flying = shown.filter((f) => f.flight && ["enroute", "departed", "boarding"].includes(phase(f.flight, now)));
  const upcoming = shown.filter((f) => f.flight && !flying.includes(f) && arrTime(f.flight) > now);
  const idle = shown.filter((f) => !flying.includes(f) && !upcoming.includes(f));
  const save = () => {
    if (!name.trim()) return;
    const p = parseFlightNumber(flight);
    const fl = p ? demoSearch(p.airline, p.number, localDate(now, Intl.DateTimeFormat().resolvedOptions().timeZone))[0] : undefined;
    actions.addFriend({ id: "f" + Date.now(), name: name.trim(), color: ["#30D158", "#64D2FF", "#FF9F0A", "#BF5AF2"][Date.now() % 4], flight: fl });
    setAdding(false); setName(""); setFlight("");
  };
  const group = (title: string, list: Friend[]) => list.length > 0 && (
    <div key={title}>
      <SectionTitle>{title}</SectionTitle>
      <div className="list">
        {list.map((fr) => {
          const f = fr.flight;
          const h = f ? headline(f, now) : null;
          return (
            <button key={fr.id} className="tile press" style={{ display: "flex", gap: 14, alignItems: "center", padding: 14 }} onClick={() => f && onOpen(fr.id)}>
              <div className="badge" style={{ width: 44, height: 44, background: fr.color + "38", color: fr.color, fontSize: 16 }}>{initials(fr.name)}</div>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontWeight: 600 }}>{fr.name}</div>
                {f ? (
                  <>
                    <div className="sec" style={{ fontSize: 13 }}>{flightCode(f)} to {f.arr.city}</div>
                    <div style={{ fontSize: 13, fontWeight: 500, color: toneColor[h!.tone] }}>{h!.title}</div>
                  </>
                ) : <div className="sec" style={{ fontSize: 13 }}>No upcoming flights</div>}
              </div>
              {f && (
                <div style={{ textAlign: "right", width: 64 }}>
                  <div style={{ font: "600 20px var(--rounded)" }}>{f.arr.iata}</div>
                  {(phase(f, now) === "enroute" || phase(f, now) === "departed") && <Track value={progress(f, now)} color="var(--green)" />}
                </div>
              )}
            </button>
          );
        })}
      </div>
    </div>
  );
  return (
    <Scaffold flights={shown.flatMap((f) => (f.flight && arrTime(f.flight) > now - 6 * 3600_000 ? [f.flight] : []))} now={now} theme={theme}
      onSelect={(id) => { const fr = friends.find((x) => x.flight?.id === id); if (fr) onOpen(fr.id); }} onExpand={onExpand}>
      <div className="header">
        <div className="grow">
          <h1 className="title">Friends</h1>
          <div className="subtitle">{flying.length ? `${flying.length} in the air now` : `${friends.length} friends`}</div>
        </div>
        <button className="gbtn glass" onClick={() => setAdding((a) => !a)} aria-label="Add friend"><Icon name="personPlus" size={20} /></button>
      </div>
      {adding && (
        <div className="tile rows" style={{ marginBottom: 8 }}>
          <label className="row"><span className="grow">Name</span><input value={name} onChange={(e) => setName(e.target.value)} placeholder="Required" /></label>
          <label className="row"><span className="grow">Their flight today</span><input value={flight} onChange={(e) => setFlight(e.target.value)} placeholder="e.g. QF1" /></label>
          <button className="row" style={{ justifyContent: "center", color: "var(--blue)", fontWeight: 600 }} onClick={save}>Add Friend</button>
        </div>
      )}
      {friends.length > 1 && (
        <div className="fchips">
          <button className={"fchip glass" + (sel === null ? " on" : "")} onClick={() => setSel(null)}>All</button>
          {friends.map((fr) => (
            <button key={fr.id} className={"fchip glass" + (sel === fr.id ? " on" : "")} onClick={() => setSel(sel === fr.id ? null : fr.id)}>
              <span className="fav" style={{ background: fr.color }}>{initials(fr.name)}</span>{fr.name.split(/\s+/)[0]}
            </button>
          ))}
        </div>
      )}
      {friends.length === 0 && <div className="tile sec" style={{ textAlign: "center", padding: 26 }}>Add a friend with their flight number to follow it.</div>}
      {group("In the air", flying)}
      {group("Upcoming", upcoming)}
      {group("Not flying", idle)}
    </Scaffold>
  );
}

export function Passport({ flights, now, settings, theme, onOpen, onExpand }: {
  flights: Flight[]; now: number; settings: Settings; theme: "light" | "dark"; onOpen: (id: string) => void; onExpand: () => void;
}) {
  const [range, setRange] = useState<"this" | "last" | "all">("this");
  const y = new Date(now).getFullYear();
  const past = flights.filter((f) => arrTime(f) <= now && (range === "all" || new Date(f.depSched).getFullYear() === (range === "this" ? y : y - 1)));
  const km = past.reduce((a, f) => a + (f.distanceKm ?? 0), 0);
  const ms = past.reduce((a, f) => a + (arrTime(f) - depTime(f)), 0);
  const airports = new Map<string, number>();
  past.forEach((f) => [f.dep, f.arr].forEach((p) => airports.set(p.iata, (airports.get(p.iata) ?? 0) + 1)));
  const airlines = new Map<string, number>();
  past.forEach((f) => airlines.set(f.airline, (airlines.get(f.airline) ?? 0) + 1));
  const longest = [...past].sort((a, b) => arrTime(b) - depTime(b) - (arrTime(a) - depTime(a)))[0];
  const top = [...airports.entries()].sort((a, b) => b[1] - a[1])[0];
  const routes = new Map<string, Flight[]>();
  past.forEach((f) => { const k = `${f.dep.iata} → ${f.arr.iata}`; routes.set(k, [...(routes.get(k) ?? []), f]); });
  const onTime = past.filter((f) => (arrTime(f) - f.arrSched) / 60000 < 15).length;
  const stat = (v: string, k: string, icon: string) => (
    <div className="tile"><div className="sec" style={{ display: "flex", height: 18, alignItems: "center" }}>{icon === "plane" ? <Plane size={16} /> : <Icon name={icon} size={17} />}</div><div style={{ font: "600 24px var(--rounded)" }}>{v}</div><div className="sec" style={{ fontSize: 13 }}>{k}</div></div>
  );
  return (
    <Scaffold flights={past} now={now} theme={theme} mode="history" onSelect={onOpen} onExpand={onExpand}>
      <div className="header"><div className="grow"><h1 className="title">Passport</h1><div className="subtitle">{past.length} flights · {fmtDistance(km, settings.units)}</div></div></div>
      <div className="segctl">
        {([["this", String(y)], ["last", String(y - 1)], ["all", "All Time"]] as const).map(([k, l]) => (
          <button key={k} className={range === k ? "on" : ""} onClick={() => setRange(k)}>{l}</button>
        ))}
      </div>
      {past.length === 0 ? <div className="tile sec" style={{ textAlign: "center", padding: 26 }}>Flights you've taken in this period appear here.</div> : (
        <>
          {(() => {
            const long = past.filter((f) => (f.distanceKm ?? 0) > 3940).length;
            const lost = past.reduce((a, f) => a + Math.max(0, Math.round((arrTime(f) - f.arrSched) / 60000)), 0);
            const late = past.filter((f) => (arrTime(f) - f.arrSched) / 60000 >= 15);
            const avg = late.length ? Math.round(late.reduce((a, f) => a + (arrTime(f) - f.arrSched) / 60000, 0) / late.length) : 0;
            const types = new Map<string, Flight[]>();
            past.forEach((f) => { if (f.aircraftModel) types.set(f.aircraftModel, [...(types.get(f.aircraftModel) ?? []), f]); });
            const topType = [...types.entries()].sort((a, b) => b[1].length - a[1].length)[0];
            const hrs = (x: number) => `${Math.floor(x / 3.6e6)}h ${String(Math.round((x % 3.6e6) / 6e4)).padStart(2, "0")}m`;
            const period = range === "all" ? "All-time" : String(range === "this" ? y : y - 1);
            const mrz = (`P<WSEAT<<${past.length}FLT<<${Math.round(km)}KM<<${Math.floor(ms / 3.6e6)}H<<${airports.size}APT<<${airlines.size}AL` + "<".repeat(44)).slice(0, 44);
            return (
              <div className="list">
                <div className="pcard passport">
                  <div className="ptitle">{period.toUpperCase()} WINDOW SEAT PASSPORT</div>
                  <div className="psub">PASSPORT • PASS • PASAPORTE</div>
                  <div className="pgrid">
                    <div><span>FLIGHTS</span><b>{past.length}</b><i>{long} Long Haul</i></div>
                    <div><span>DISTANCE</span><b>{fmtDistance(km, settings.units)}</b><i>{(km / 40075).toFixed(1)}x around the world</i></div>
                    <div><span>FLIGHT TIME</span><b>{hrs(ms)}</b></div>
                    <div style={{ display: "flex", gap: 18 }}><div><span>AIRPORTS</span><b>{airports.size}</b></div><div><span>AIRLINES</span><b>{airlines.size}</b></div></div>
                  </div>
                  <div className="mrz">{mrz}</div>
                </div>
                <div className="pcard delays">
                  <b style={{ font: "700 40px var(--rounded)" }}>{lost >= 120 ? `${Math.floor(lost / 60)}h ${lost % 60}m` : lost}</b>
                  <div style={{ fontWeight: 600 }}>{lost >= 120 ? "lost to delays" : "minutes lost to delays"}</div>
                  <div style={{ opacity: 0.8, fontSize: 14 }}>{late.length ? `${late.length} delayed flight${late.length > 1 ? "s" : ""} averaged ${fmtDuration(avg * 60000)} late.` : "No flight arrived 15m or more late."}</div>
                </div>
                <div className="tile">
                  <div className="sec" style={{ fontSize: 13, fontWeight: 600 }}>Most flown aircraft</div>
                  <div style={{ font: "700 22px var(--rounded)" }}>{topType ? topType[0] : "No aircraft yet"}</div>
                  <div className="sec" style={{ fontSize: 13 }}>{topType ? `${topType[1].length} flight${topType[1].length > 1 ? "s" : ""} • ${Math.round(topType[1].reduce((a, f) => a + arrTime(f) - depTime(f), 0) / 3.6e6)} hours` : "Aircraft types appear once flights report them."}</div>
                  {topType && <div style={{ marginTop: 8, display: "grid", placeItems: "center" }}><AircraftArt model={topType[0]} tail={airlineFor(topType[1][0].airline).color} width={280} /></div>}
                </div>
              </div>
            );
          })()}
          <SectionTitle>Records</SectionTitle>
          <div className="list">
            {longest && <button className="tile press" onClick={() => onOpen(longest.id)}><div className="sec" style={{ fontSize: 12 }}>Longest flight</div><b>{longest.dep.iata} → {longest.arr.iata} · {fmtDuration(arrTime(longest) - depTime(longest))}</b></button>}
            {top && <div className="tile"><div className="sec" style={{ fontSize: 12 }}>Most visited airport</div><b>{top[0]} · {top[1]} visits</b></div>}
          </div>
          <SectionTitle>Top routes</SectionTitle>
          <div className="list">
            {[...routes.entries()].sort((a, b) => b[1].length - a[1].length).slice(0, 5).map(([k, list]) => (
              <button key={k} className="tile press" style={{ display: "flex", gap: 12, alignItems: "center", padding: 14 }} onClick={() => onOpen(list[list.length - 1].id)}>
                <AirlineBadge code={list[0].airline} size={34} />
                <div><b>{k}</b><div className="sec" style={{ fontSize: 13 }}>{list.length} flight{list.length > 1 ? "s" : ""}</div></div>
              </button>
            ))}
          </div>
          <SectionTitle>Airlines</SectionTitle>
          <div className="tile rows">
            {[...airlines.entries()].sort((a, b) => b[1] - a[1]).map(([c, n]) => (
              <div className="row" key={c}><AirlineBadge code={c} size={30} /><span className="grow">{airlineFor(c).name}</span><span className="val">{n}</span></div>
            ))}
          </div>
        </>
      )}
    </Scaffold>
  );
}
