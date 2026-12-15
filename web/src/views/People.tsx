import { useMemo, useState, type ReactNode } from "react";
import { createPortal } from "react-dom";
import type { Flight, Friend, Settings } from "../lib/types";
import { arrTime, depTime, fmtDate, fmtDistance, fmtDuration, phase } from "../lib/flight";
import { airlineFor, parseFlightNumber } from "../data/airlines";
import { airportFor } from "../data/airports";
import { localDate } from "../lib/demo";
import { searchFlights } from "../lib/api";
import { friendFlight, shareLink } from "../lib/more";
import { EditFriend, YearReview } from "./More";
import { actions, useAppState } from "../lib/store";
import { AirlineBadge } from "../components/AirlineBadge";
import { FlightCard, Scaffold, ShareChip, Sheet, SheetHeader, useChrome } from "../components/UI";
import { AircraftArt } from "../components/AircraftArt";
import { MapView } from "../components/MapView";
import { Chevron, Close, Icon, Plane, Plus, Search as SearchIcon, Share } from "../components/Icons";
import { CountryDot } from "./Search";
import { AircraftStats } from "./AircraftStats";

const initials = (n: string) => n.split(/\s+/).map((w) => w[0]).join("").slice(0, 2).toUpperCase();

/* ------------------------------------------------------------------ Friends */

/** My next flights, one line and one link each. */
function myFlightsText(flights: Flight[], now: number, name?: string): string {
  const next = flights.filter((f) => arrTime(f) > now).sort((a, b) => depTime(a) - depTime(b)).slice(0, 5);
  if (!next.length) return "No upcoming flights";
  return next.map((f) => `${f.airline} ${f.number} ${f.dep.city} to ${f.arr.city}, ${fmtDate(f.depSched, f.dep.tz)}\n${shareLink(f, name)}`).join("\n\n");
}

export function Friends({ friends, now, theme, onOpen }: {
  friends: Friend[]; now: number; theme: "light" | "dark"; onOpen: (friendId: string) => void; onExpand?: () => void;
}) {
  const { flights: mine, settings: { name: myName } } = useAppState();
  const [intro, setIntro] = useState(false);
  const [jump, setJump] = useState(false);
  const [sel, setSel] = useState<string | null>(null);
  const shown = friends.filter((f) => !sel || f.id === sel);
  const [edit, setEdit] = useState<Friend | null>(null);
  // One row per upcoming flight; friends without one are listed underneath.
  const withFlights = shown.flatMap((fr) => fr.flights.filter((f) => arrTime(f) > now - 6 * 3600_000).map((flight) => ({ ...fr, flight })))
    .sort((a, b) => depTime(a.flight) - depTime(b.flight));
  const idle = shown.filter((fr) => !withFlights.some((x) => x.id === fr.id));
  const c = useChrome();
  return (
    <Scaffold flights={withFlights.map((f) => f.flight)} now={now} theme={theme}
      onSelect={onOpen}>
      <SheetHeader title="Friends" shareText="Friends' flights" extra={
        <button className="rbtn" onClick={() => setJump((v) => !v)} aria-label="More"><Icon name="dots" size={22} /></button>
      } />
      <div className="fchips" style={{ alignItems: "center" }}>
        <button className={"fchip" + (sel === null ? " on2" : "")} style={{ height: 40, padding: "0 16px", fontSize: 17, background: "var(--field)" }} onClick={() => setJump(true)}>
          {sel ? friends.find((f) => f.id === sel)?.name.split(" ")[0] : "Everyone"}
        </button>
        <button style={{ display: "inline-flex", alignItems: "center", gap: 8, color: "var(--blue)", fontSize: 17, fontWeight: 600, marginLeft: 6 }} onClick={() => setIntro(true)}>
          <span style={{ width: 26, height: 26, borderRadius: 13, background: "var(--blue)", color: "#fff", display: "grid", placeItems: "center" }}><Plus size={14} /></span> Add Friend
        </button>
      </div>
      {withFlights.length === 0 && idle.length === 0 ? (
        <div className="empty" style={{ paddingTop: 120 }}>
          <b>Add Friends' Flights</b>
          <span>Add a friend to follow their flights, or tap <i className="inl"><SearchIcon size={10} /></i> Search to add a flight</span>
        </div>
      ) : (
        <div className="list flush">
          {withFlights.map((fr, i) => (
            <FlightCard key={fr.flight.id} f={fr.flight} now={now} divider={i < withFlights.length - 1 || idle.length > 0} onClick={() => onOpen(fr.flight.id)}
              lead={<>
                <span className="avatar-lead" style={{ background: fr.color }}>{initials(fr.name)}
                  {["enroute", "departed"].includes(phase(fr.flight, now)) && <span className="pb"><Plane size={11} style={{ transform: "rotate(90deg)" }} /></span>}
                </span>
                <span className="unit" style={{ marginTop: 4 }}>{fr.name.split(" ")[0].toUpperCase()}</span>
              </>} />
          ))}
          {idle.map((fr) => {
            const last = friendFlight(fr, now);
            return (
              <button key={fr.id} className="arow" onClick={() => (last ? onOpen(last.id) : setEdit(fr))}>
                <span className="avatar-lead" style={{ background: fr.color }}>{initials(fr.name)}</span>
                <span className="t"><b>{fr.name}</b><span>{last ? `Last flight ${last.airline} ${last.number} to ${last.arr.city}` : "No flights yet"}</span></span>
              </button>
            );
          })}
        </div>
      )}
      {jump && createPortal(
        <>
          <div className="menu-catch" onClick={() => setJump(false)} />
          <div className="menu" style={{ left: 20, top: 140 }}>
            <div className="mi sec" style={{ fontSize: 15 }}>Jump To</div>
            <button onClick={() => { setSel(null); setJump(false); }}><Icon name="check" size={18} color={sel ? "transparent" : "currentColor"} /> Everyone</button>
            {friends.map((f) => (
              <button key={f.id} onClick={() => { setSel(f.id); setJump(false); }}>
                <Icon name="check" size={18} color={sel === f.id ? "currentColor" : "transparent"} />
                <span className="avatar-lead" style={{ width: 26, height: 26, fontSize: 11, background: f.color }}>{initials(f.name)}</span>{f.name}
                <span className="r" role="button" aria-label={`Edit ${f.name}`} onClick={(e) => { e.stopPropagation(); setJump(false); setSel(null); setEdit(f); }}><Icon name="note" size={18} /></span>
              </button>
            ))}
            <div className="sep" />
            <button onClick={() => { setJump(false); setIntro(true); }}><Icon name="personPlus" size={18} /> Add Friend</button>
            <button onClick={() => { setJump(false); c.share(myFlightsText(mine, now, myName)); }}><Share size={18} /> Share My Flights</button>
          </div>
        </>, document.querySelector(".phone")!
      )}
      {edit && createPortal(<EditFriend fr={edit} onClose={() => setEdit(null)} />, document.querySelector(".phone")!)}
      {intro && createPortal(<FriendIntro now={now} onClose={() => setIntro(false)} />, document.querySelector(".phone")!)}
    </Scaffold>
  );
}

function FriendIntro({ now, onClose }: { now: number; onClose: () => void }) {
  const [name, setName] = useState("");
  const [flight, setFlight] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const save = async () => {
    if (!name.trim() || busy) return;
    let fl: Flight | undefined;
    if (flight.trim()) {
      const p = parseFlightNumber(flight);
      if (!p) { setError("Check the flight number."); return; }
      setBusy(true);
      setError("");
      try {
        fl = (await searchFlights(p.airline, p.number, localDate(now, Intl.DateTimeFormat().resolvedOptions().timeZone)))[0];
      } catch (e) {
        setError((e as Error).message);
        return;
      } finally {
        setBusy(false);
      }
      if (!fl) { setError("No flight found today with that number."); return; }
    }
    actions.addFriend({ id: "f" + Date.now(), name: name.trim(), color: ["#30D158", "#64D2FF", "#FF9F0A", "#BF5AF2", "#FF375F"][Date.now() % 5], flights: fl ? [fl] : [] });
    onClose();
  };
  const pin = (x: number, y: number, n: string, bg: string) => (
    <div className="pin" style={{ left: x, top: y }}><div className="face" style={{ background: bg }}>{n[0]}</div><span className="nm">{n.toUpperCase()}</span></div>
  );
  return (
    <Sheet title="" onClose={onClose}>
      <div className="intro-art">
        <div className="globe">
          {pin(-20, 20, "Mum", "#ff8a80")}
          {pin(180, -10, "Sam", "#ffb74d")}
          {pin(80, 110, "Alex", "#64b5f6")}
          <span className="tag" style={{ left: -10, top: 120, background: "#ff3b30", color: "#fff" }}>DELAYED</span>
          <span className="tag" style={{ left: 190, top: 110, background: "#ffcc00", color: "#000" }}>LANDED</span>
          <span className="tag" style={{ left: 150, top: 200, background: "#fff", color: "#000" }}>IN 8H 55M</span>
        </div>
      </div>
      <h2 style={{ fontSize: 30, margin: "4px 0 8px" }}>Window Seat Friends</h2>
      <p style={{ fontSize: 18, margin: "0 0 18px", lineHeight: 1.35 }}>Follow the flights of friends and family. Their flights appear on your map and in Friends, and never count in your Passport.</p>
      <div className="bfield" style={{ marginBottom: 10 }}><Icon name="person" size={20} color="var(--sec)" /><input style={{ textTransform: "none" }} value={name} onChange={(e) => setName(e.target.value)} placeholder="Name" /></div>
      <div className="bfield"><Icon name="ticket" size={20} color="var(--sec)" /><input value={flight} onChange={(e) => setFlight(e.target.value)} placeholder="Their flight today (optional)" /></div>
      {error && <div style={{ color: "var(--red)", marginTop: 10 }}>{error}</div>}
      <button className="bigbtn" style={{ marginTop: 18 }} disabled={!name.trim() || busy} onClick={save}>{busy ? "Searching…" : "Continue"}</button>
    </Sheet>
  );
}

/* ------------------------------------------------------------------ Stats helpers */

const REGION: Record<string, string> = {
  AU: "Oceania", NZ: "Oceania", FJ: "Oceania", PG: "Oceania", NC: "Oceania",
  SG: "Asia", MY: "Asia", JP: "Asia", VN: "Asia", HK: "Asia", CN: "Asia", TH: "Asia", ID: "Asia", IN: "Asia", KR: "Asia", PH: "Asia", TW: "Asia",
  AE: "Middle East", QA: "Middle East", SA: "Middle East", IL: "Middle East", TR: "Europe",
  GB: "Europe", FR: "Europe", DE: "Europe", NL: "Europe", IT: "Europe", ES: "Europe", IE: "Europe", CH: "Europe", AT: "Europe", DK: "Europe", SE: "Europe", NO: "Europe", FI: "Europe", PT: "Europe", GR: "Europe", BE: "Europe", PL: "Europe", RU: "Europe",
  US: "N. America", CA: "N. America", MX: "C. America", PA: "C. America", CR: "C. America", CU: "Caribbean", JM: "Caribbean", BS: "Caribbean",
  BR: "S. America", CL: "S. America", AR: "S. America", PE: "S. America", CO: "S. America",
  ZA: "Africa", EG: "Africa", KE: "Africa", MA: "Africa", ET: "Africa", NG: "Africa",
};
const COUNTRY_NAME: Record<string, string> = { AU: "Australia", NZ: "New Zealand", SG: "Singapore", MY: "Malaysia", JP: "Japan", VN: "Viet Nam", HK: "Hong Kong", US: "United States", GB: "United Kingdom", AE: "United Arab Emirates", FJ: "Fiji", CN: "China", TH: "Thailand", ID: "Indonesia", IN: "India", QA: "Qatar", FR: "France", DE: "Germany", CA: "Canada" };
const country = (iata: string) => airportFor(iata)?.country ?? "??";

type Period = "all" | number;

function inPeriod(f: Flight, p: Period) {
  return p === "all" || new Date(f.depSched).getFullYear() === p;
}

function stats(flights: Flight[]) {
  const km = flights.reduce((a, f) => a + (f.distanceKm ?? 0), 0);
  const ms = flights.reduce((a, f) => a + (arrTime(f) - depTime(f)), 0);
  const count = <K,>(key: (f: Flight) => K[]) => {
    const m = new Map<K, number>();
    flights.forEach((f) => key(f).forEach((k) => m.set(k, (m.get(k) ?? 0) + 1)));
    return [...m.entries()].sort((a, b) => b[1] - a[1]);
  };
  const airports = count((f) => [...new Set([f.dep.iata, f.arr.iata])]);
  const airlines = count((f) => [f.airline]);
  const routes = count((f) => [[f.dep.iata, f.arr.iata].join("-")]);
  const countries = count((f) => [...new Set([country(f.dep.iata), country(f.arr.iata)])]);
  const types = count((f) => (f.aircraftModel ? [f.aircraftModel] : []));
  const domestic = flights.filter((f) => country(f.dep.iata) === country(f.arr.iata)).length;
  const long = flights.filter((f) => (f.distanceKm ?? 0) > 3940).length;
  const lateBy = (f: Flight) => Math.round((arrTime(f) - f.arrSched) / 60000);
  const late = flights.filter((f) => lateBy(f) >= 15);
  const lostMin = flights.reduce((a, f) => a + Math.max(0, lateBy(f)), 0);
  const avgLate = late.length ? Math.round(late.reduce((a, f) => a + lateBy(f), 0) / late.length) : 0;
  const byDist = [...flights].sort((a, b) => (a.distanceKm ?? 0) - (b.distanceKm ?? 0));
  const byTime = [...flights].sort((a, b) => arrTime(a) - depTime(a) - (arrTime(b) - depTime(b)));
  return { km, ms, airports, airlines, routes, countries, types, domestic, long, late, lostMin, avgLate, byDist, byTime, lateBy };
}

const hm = (ms: number) => {
  const m = Math.round(ms / 60000);
  const d = Math.floor(m / 1440);
  return d >= 1 ? `${d}d ${Math.floor((m % 1440) / 60)}h` : `${Math.floor(m / 60)}h ${m % 60}m`;
};

/* ------------------------------------------------------------------ Passport tab */

/** Newest year with a past flight. */
const newestYear = (flights: Flight[], now: number) => Math.max(0, ...flights.filter((f) => arrTime(f) <= now).map((f) => new Date(f.depSched).getFullYear())) || null;

type Sort = "date" | "from" | "to" | "airline" | "aircraft" | "tail";

export function Passport({ flights, now, settings, theme, onOpen }: {
  flights: Flight[]; now: number; settings: Settings; theme: "light" | "dark"; onOpen: (id: string) => void; onExpand?: () => void;
}) {
  const [period, setPeriod] = useState<Period>("all");
  const [full, setFull] = useState<null | "flights" | "delays" | "aircraft">(null);
  const [sort, setSort] = useState<Sort>("date");
  const [desc, setDesc] = useState(true);
  const [compact, setCompact] = useState(false);
  const [review, setReview] = useState(false);
  const reviewYear = period === "all" ? newestYear(flights, now) : period;
  const [find, setFind] = useState<string | null>(null);
  // The log also keeps cancelled and archived flights; they don't count in the stats.
  const log = flights.filter((f) => arrTime(f) <= now || f.archived || phase(f, now) === "landed");
  const done = log.filter((f) => phase(f, now) === "landed" || (phase(f, now) === "diverted" && arrTime(f) <= now));
  const years = [...new Set(done.map((f) => new Date(f.depSched).getFullYear()))].sort((a, b) => b - a);
  const past = done.filter((f) => inPeriod(f, period));
  const s = stats(past);
  const units = settings.units;
  const label = period === "all" ? "ALL-TIME" : String(period);
  const mrz = (`${label}<<WINDOW<SEAT<<${past.length}FLT<<${Math.round(s.km)}KM<<${s.airports.length}APT<<${s.airlines.length}AL` + "<".repeat(60)).slice(0, 52);

  const keyOf = (f: Flight): string => ({
    date: String(new Date(f.depSched).getFullYear()), from: f.dep.city, to: f.arr.city,
    airline: airlineFor(f.airline).name, aircraft: f.aircraftModel ?? "Unknown aircraft", tail: f.aircraftReg ?? "Unknown tail",
  })[sort];
  const list = log.filter((f) => inPeriod(f, period))
    .filter((f) => !find || `${f.airline}${f.number} ${f.dep.city} ${f.arr.city} ${f.dep.iata} ${f.arr.iata} ${f.aircraftModel ?? ""} ${f.aircraftReg ?? ""}`.toLowerCase().includes(find.toLowerCase()))
    .sort((a, b) => (sort === "date" ? (desc ? depTime(b) - depTime(a) : depTime(a) - depTime(b)) : keyOf(a).localeCompare(keyOf(b)) * (desc ? 1 : -1) || depTime(b) - depTime(a)));
  const groups = new Map<string, Flight[]>();
  list.forEach((f) => groups.set(keyOf(f), [...(groups.get(keyOf(f)) ?? []), f]));

  return (
    <Scaffold flights={past} now={now} theme={theme} mode="history" onSelect={onOpen} pinned={<>
      <SheetHeader title="Passport" shareText={`${past.length} flights • ${fmtDistance(s.km, units)}`} />
      <div className="chiprow" style={{ marginBottom: 0, paddingBottom: 12 }}>
        {(["all", ...years] as Period[]).map((p) => <button key={p} className={period === p ? "on" : ""} onClick={() => setPeriod(p)}>{p === "all" ? "All-Time" : p}</button>)}
      </div></>}>
      {past.length === 0 ? (
        <div className="empty" style={{ paddingTop: 80 }}><b>No Past Flights</b><span>Flights you've taken appear here with your stats.</span></div>
      ) : (
        <div className="list">
          {reviewYear && <button className="promo" onClick={() => setReview(true)}><Icon name="passport" size={34} strokeWidth={1.6} /><div><b>{reviewYear} Year in Review</b><span>See your year in the air</span></div></button>}
          <div className="pcard passport">
            <button className="pshare" onClick={() => setFull("flights")} aria-label="Share"><Share size={18} color="#fff" /></button>
            <div className="ptitle">{label} PASSPORT</div>
            <div className="psub">▭ PASSPORT • PASS • PASAPORTE</div>
            <div className="pgrid">
              <div><span>FLIGHTS</span><b>{past.length}</b><i>{s.long} Long Haul</i></div>
              <div><span>DISTANCE</span><b>{fmtDistance(s.km, units)}</b><i>{(s.km / 40075).toFixed(1)}x around the world</i></div>
              <div><span>FLIGHT TIME</span><b>{hm(s.ms)}</b></div>
              <div style={{ display: "flex", gap: 22 }}><div><span>AIRPORTS</span><b>{s.airports.length}</b></div><div><span>AIRLINES</span><b>{s.airlines.length}</b></div></div>
            </div>
            <button className="pbtn" onClick={() => setFull("flights")}>All Flight Stats <Chevron size={13} /></button>
          </div>
          <div className="pcard delays">
            <button className="pshare" onClick={() => setFull("delays")} aria-label="Share"><Share size={18} color="#fff" /></button>
            <b style={{ font: "700 64px/1 -apple-system, 'Inter Variable', system-ui, sans-serif" }}>{s.lostMin >= 120 ? Math.round(s.lostMin / 60) : s.lostMin}</b>
            <div style={{ fontSize: 20, fontWeight: 600, marginTop: 6 }}>{s.lostMin >= 120 ? "hours lost from delays" : "minutes lost from delays"}</div>
            <div style={{ opacity: 0.75, fontSize: 17 }}>{s.late.length ? `Delayed flights averaged ${fmtDuration(s.avgLate * 60000)} late` : "No flight arrived 15m or more late"}</div>
            <button className="pbtn" onClick={() => setFull("delays")}>All Delay Stats <Chevron size={13} /></button>
          </div>
          <div className="pcard aircraft">
            <div style={{ fontSize: 20, fontWeight: 600 }}>Most flown aircraft</div>
            <div style={{ font: "300 38px/1.1 -apple-system, 'Inter Variable', system-ui, sans-serif", marginTop: 2 }}>{s.types[0] ? shortType(s.types[0][0]) : "None yet"}</div>
            <div style={{ fontSize: 17, opacity: 0.7 }}>{s.types[0] ? `${s.types[0][1]} flight${s.types[0][1] > 1 ? "s" : ""}` : "No flights with a known aircraft yet."}</div>
            {s.types[0] && <div style={{ margin: "8px -6px 0" }}><AircraftArt model={s.types[0][0]} tail="#ffffff" width={360} /></div>}
            <button className="pbtn" onClick={() => setFull("aircraft")}>All Aircraft Stats <Chevron size={13} /></button>
          </div>
        </div>
      )}

      {log.length > 0 && (
        <>
          <div style={{ display: "flex", alignItems: "center", marginTop: 26 }}>
            <div className="h2" style={{ margin: 0, flex: 1 }}>Past Flights</div>
            <div style={{ display: "flex", borderRadius: 999, background: "var(--field)", padding: 3 }}>
              <button className={`rbtn`} style={{ width: 36, height: 32, borderRadius: 16, boxShadow: compact ? undefined : "none", background: compact ? "var(--card)" : "transparent" }} onClick={() => setCompact(true)} aria-label="Compact"><Icon name="filter" size={18} /></button>
              <button className={`rbtn`} style={{ width: 36, height: 32, borderRadius: 16, boxShadow: !compact ? undefined : "none", background: !compact ? "var(--card)" : "transparent" }} onClick={() => setCompact(false)} aria-label="List"><Icon name="list" size={18} /></button>
            </div>
          </div>
          <div className="sortrow">
            <button className="srch" onClick={() => setFind(find === null ? "" : null)} aria-label="Search"><SearchIcon size={17} /></button>
            {([["date", "Date"], ["from", "From"], ["to", "To"], ["airline", "Airline"], ["aircraft", "Aircraft"], ["tail", "Tail"]] as [Sort, string][]).map(([k, l]) => (
              <button key={k} className={sort === k ? "on" : ""} onClick={() => (sort === k ? setDesc(!desc) : (setSort(k), setDesc(k === "date")))}>{l}{sort === k && (desc ? " ↓" : " ↑")}</button>
            ))}
          </div>
          {find !== null && <div className="sortsearch"><SearchIcon size={15} /><input autoFocus value={find} onChange={(e) => setFind(e.target.value)} placeholder="Flight, city, aircraft or tail" /><button onClick={() => setFind(null)}><Close size={10} color="currentColor" /></button></div>}
          <div className="pflist">
            {[...groups.entries()].map(([g, fs]) => (
              <div key={g}>
                <div className="yr"><b style={{ fontWeight: 600 }}>{g}</b><span>{fs.length} FLIGHT{fs.length > 1 ? "S" : ""}</span></div>
                {fs.map((f) => (
                  <button key={f.id} className="pfr" onClick={() => onOpen(f.id)} style={compact ? { paddingTop: 6 } : undefined}>
                    <AirlineBadge code={f.airline} size={compact ? 22 : 30} />
                    <div className="t" style={compact ? { paddingBottom: 6 } : undefined}>
                      {!compact && <div className="l1"><span>{f.airline} {f.number}  {f.dep.iata} → {f.arr.iata}{phase(f, now) === "cancelled" ? <em style={{ color: "var(--red)", fontStyle: "normal" }}> Cancelled</em> : f.archived ? " • Archived" : ""}</span><span>{fmtDate(f.depSched, f.dep.tz, { day: "numeric", month: "short", year: "numeric" })}</span></div>}
                      <div className="l2" style={compact ? { fontSize: 16, display: "flex", justifyContent: "space-between" } : undefined}><span><b>{f.dep.city}</b> to <b>{f.arr.city}</b></span>{compact && <span className="sec" style={{ fontSize: 14 }}>{fmtDate(f.depSched, f.dep.tz, { day: "numeric", month: "short" })}</span>}</div>
                    </div>
                  </button>
                ))}
              </div>
            ))}
          </div>
        </>
      )}

      {review && reviewYear && createPortal(<YearReview year={reviewYear} flights={done.filter((f) => inPeriod(f, reviewYear))} units={units} onClose={() => setReview(false)} />, document.querySelector(".phone")!)}
      {full && createPortal(<>{full === "flights" && <PassportStats flights={done} initial={period} years={years} units={units} onClose={() => setFull(null)} onOpen={(id) => { setFull(null); onOpen(id); }} />}
      {full === "aircraft" && <AircraftStats flights={done} initial={period} years={years} units={units} onClose={() => setFull(null)} />}
      {full === "delays" && <DelayReport flights={done} initial={period} years={years} onClose={() => setFull(null)} />}</>, document.querySelector(".phone")!)}
    </Scaffold>
  );
}

const shortType = (m: string) => m.replace(/^(Airbus|Boeing|Embraer|Bombardier|De Havilland)\s+/i, "").replace(/-\d{3}(?=neo|ER|$)/, (x) => x);

/* ------------------------------------------------------------------ Full-screen stats */

function FsTop({ title, period, years, setPeriod, onClose, onShare }: { title: string; period: Period; years: number[]; setPeriod: (p: Period) => void; onClose: () => void; onShare: () => void }) {
  return (
    <div className="top">
      <div className="bar">
        <button className="cbtn" onClick={onClose} aria-label="Close"><Close size={15} color="#fff" /></button>
        <h2>{title}</h2>
        <button className="cbtn" onClick={onShare} aria-label="Share"><Share size={19} color="#fff" /></button>
      </div>
      <div className="per">
        {(["all", ...years] as Period[]).map((p) => <button key={p} className={period === p ? "on" : ""} onClick={() => setPeriod(p)}>{p === "all" ? "ALL-TIME" : p}</button>)}
      </div>
    </div>
  );
}

function Section({ title, onShare, children }: { title: string; onShare?: () => void; children: ReactNode }) {
  return (
    <div className="sec2">
      <div className="hd"><h3>{title}</h3>{onShare && <ShareChip onClick={onShare} />}</div>
      {children}
    </div>
  );
}

function Bars({ rows, left }: { rows: [string, number][]; left?: (k: string) => ReactNode }) {
  const max = Math.max(1, ...rows.map((r) => r[1]));
  return (
    <div style={{ marginTop: 14 }}>
      {rows.map(([k, n]) => (
        <div className="hbar" key={k} style={left ? { gridTemplateColumns: "40px 1fr 30px" } : undefined}>
          <span>{left ? left(k) : k}</span><span><i style={{ width: `${Math.max(8, (n / max) * 100)}%` }} /></span><span className="n">{n}</span>
        </div>
      ))}
    </div>
  );
}

function Record({ f, value, onOpen }: { f?: Flight; value: string; onOpen?: (id: string) => void }) {
  if (!f) return null;
  return (
    <button className="rec" style={{ width: "100%", textAlign: "left" }} onClick={() => onOpen?.(f.id)}>
      <AirlineBadge code={f.airline} size={30} />
      <div className="t"><b>{f.dep.city} → {f.arr.city}</b><span>{f.airline} {f.number} • {fmtDate(f.depSched, f.dep.tz, { day: "numeric", month: "short", year: "numeric" })}</span></div>
      <span className="v">{value}</span>
    </button>
  );
}

function PassportStats({ flights, initial, years, units, onClose, onOpen }: { flights: Flight[]; initial: Period; years: number[]; units: "km" | "mi"; onClose: () => void; onOpen: (id: string) => void }) {
  const c = useChrome();
  const [period, setPeriod] = useState<Period>(initial);
  const [per, setPer] = useState<"year" | "month" | "weekday">("weekday");
  const [more, setMore] = useState<Record<string, boolean>>({});
  const past = flights.filter((f) => inPeriod(f, period));
  const s = useMemo(() => stats(past), [past.length, period]);
  const label = period === "all" ? "ALL-TIME" : String(period);
  const share = (what: string) => c.share(`${label} ${what}`);
  const buckets = (() => {
    if (per === "weekday") {
      const n = [0, 0, 0, 0, 0, 0, 0];
      past.forEach((f) => n[(new Date(f.depSched).getDay() + 6) % 7]++);
      return ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"].map((d, i) => [d, n[i]] as [string, number]);
    }
    if (per === "month") {
      const n = Array(12).fill(0);
      past.forEach((f) => n[new Date(f.depSched).getMonth()]++);
      return ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"].map((d, i) => [d, n[i]] as [string, number]);
    }
    const ys = [...years].reverse();
    return ys.map((y) => [String(y).slice(2), past.filter((f) => new Date(f.depSched).getFullYear() === y).length] as [string, number]);
  })();
  const maxB = Math.max(1, ...buckets.map((b) => b[1]));
  const regions = ["Asia", "Oceania", "Africa", "C. America", "Caribbean", "Europe", "Middle East", "N. America", "S. America"];
  const regionCount = (r: string) => s.countries.filter(([cc]) => REGION[cc] === r).length;
  const mrz = (`${label}<<WINDOW<SEAT<<${past.length}FLT<<${Math.round(s.km)}KM<<${s.airports.length}APT` + "<".repeat(60)).slice(0, 46);
  const top = (rows: [string, number][], key: string) => rows.slice(0, more[key] ? 50 : 8);
  const moreBtn = (rows: unknown[], key: string) => rows.length > 8 && <button className="morelink" onClick={() => setMore({ ...more, [key]: !more[key] })}>{more[key] ? "Show Less" : "Show More"}</button>;

  return (
    <div className="fs passport">
      <FsTop title="Window Seat Passport" period={period} years={years} setPeriod={setPeriod} onClose={onClose} onShare={() => share("passport")} />
      <div className="hero">
        <div style={{ height: 230, borderRadius: 16, overflow: "hidden", position: "relative" }}>
          <MapView flights={past} now={Date.now()} bottomInset={20} style="history" theme="light" look="passport" />
        </div>
        <div className="flags">{s.countries.slice(0, 8).map(([cc]) => <span key={cc} style={{ background: "#5b2ce0" }}>{cc}</span>)}</div>
        <div style={{ font: "600 21px/1.2 -apple-system, 'Inter Variable', system-ui", letterSpacing: 0.6, marginTop: 10 }}>MY WINDOW SEAT PASSPORT</div>
        <div style={{ fontSize: 12, opacity: 0.7, letterSpacing: 0.8 }}>▭ PASSPORT • PASS • PASAPORTE</div>
        <div className="pcard" style={{ padding: 0, marginTop: 16 }}>
          <div className="pgrid" style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 14 }}>
            <div><span style={{ fontSize: 13, opacity: 0.7 }}>FLIGHTS</span><b style={{ display: "block", font: "600 34px -apple-system, 'Inter Variable', sans-serif" }}>{past.length}</b></div>
            <div><span style={{ fontSize: 13, opacity: 0.7 }}>FLIGHT DISTANCE</span><b style={{ display: "block", font: "600 34px -apple-system, 'Inter Variable', sans-serif" }}>{fmtDistance(s.km, units)}</b></div>
            <div><span style={{ fontSize: 13, opacity: 0.7 }}>FLIGHT TIME</span><b style={{ display: "block", font: "600 28px -apple-system, 'Inter Variable', sans-serif" }}>{hm(s.ms)}</b></div>
            <div style={{ display: "flex", gap: 24 }}><div><span style={{ fontSize: 13, opacity: 0.7 }}>AIRPORTS</span><b style={{ display: "block", font: "600 28px -apple-system, 'Inter Variable', sans-serif" }}>{s.airports.length}</b></div><div><span style={{ fontSize: 13, opacity: 0.7 }}>AIRLINES</span><b style={{ display: "block", font: "600 28px -apple-system, 'Inter Variable', sans-serif" }}>{s.airlines.length}</b></div></div>
          </div>
        </div>
        <div style={{ font: "600 12px ui-monospace, Menlo, monospace", opacity: 0.6, marginTop: 14, whiteSpace: "nowrap", overflow: "hidden" }}>{mrz}<br />ISSUED{localDate(Date.now(), "UTC").replace(/-/g, "")}{"<".repeat(30)}</div>
      </div>

      <Section title="Flights" onShare={() => share(`${past.length} flights`)}>
        <div className="bignum">{past.length}</div>
        <div style={{ fontSize: 18, lineHeight: 1.5 }}><b style={{ fontWeight: 600 }}>{s.domestic}</b> <span className="sec">domestic</span><br /><b style={{ fontWeight: 600 }}>{past.length - s.domestic}</b> <span className="sec">international</span><br /><b style={{ fontWeight: 600 }}>{s.long}</b> <span className="sec">long haul</span></div>
        <div style={{ display: "flex", alignItems: "center", gap: 6, marginTop: 16 }}>
          <b style={{ fontSize: 15, letterSpacing: 0.4, marginRight: 10 }}>FLIGHTS PER</b>
          {(["year", "month", "weekday"] as const).map((k) => <button key={k} className="sharechip" style={per === k ? {} : { background: "none", boxShadow: "none", color: "var(--sec)" }} onClick={() => setPer(k)}>{k[0].toUpperCase() + k.slice(1)}</button>)}
        </div>
        <div className="weekbars">{buckets.map(([d, n], i) => <div key={d + i}><i style={{ height: `${(n / maxB) * 100}%` }} /></div>)}</div>
        <div className="weeklbl">{buckets.map(([d], i) => <span key={d + i}>{d}</span>)}</div>
      </Section>

      <Section title="Flight Distance" onShare={() => share(fmtDistance(s.km, units))}>
        <div className="bignum">{Math.round(units === "mi" ? s.km * 0.621371 : s.km).toLocaleString("en-AU")} <span className="u">{units}</span></div>
        <div className="sec" style={{ fontSize: 20 }}>{Math.round(units === "mi" ? s.km : s.km * 0.621371).toLocaleString("en-AU")} {units === "mi" ? "km" : "mi"}</div>
        <div style={{ fontSize: 16, marginBottom: 8 }}>Average distance: {fmtDistance(past.length ? s.km / past.length : 0, units)}</div>
        {([["Around Earth", 40075, "radial-gradient(circle at 35% 35%, #4fc3f7, #1e88e5 60%, #2e7d32)"], ["To the Moon", 384400, "radial-gradient(circle at 35% 35%, #e0e0e0, #9e9e9e)"], ["Around the Sun", 940_000_000, "radial-gradient(circle at 35% 35%, #ffd54f, #ff9800)"]] as const).map(([l, d, bg]) => {
          const x = s.km / d;
          return <div className="cmp" key={l}><i style={{ width: `${Math.min(100, Math.max(12, x * 100))}%` }} /><span className="ball" style={{ background: bg }} /><span>{x >= 0.1 ? x.toFixed(1) : x >= 0.01 ? x.toFixed(2) : x.toFixed(3)}x {l}</span></div>;
        })}
        <div className="sec" style={{ fontSize: 17, marginTop: 20 }}>Shortest flight</div>
        <Record f={s.byDist[0]} value={fmtDistance(s.byDist[0]?.distanceKm ?? 0, units)} onOpen={onOpen} />
        <div className="sec" style={{ fontSize: 17, marginTop: 20 }}>Longest flight</div>
        <Record f={s.byDist[s.byDist.length - 1]} value={fmtDistance(s.byDist[s.byDist.length - 1]?.distanceKm ?? 0, units)} onOpen={onOpen} />
      </Section>

      <Section title="Flight Time" onShare={() => share(hm(s.ms))}>
        <div className="bignum">{Math.floor(s.ms / 3.6e6)}<small>h</small> {Math.round((s.ms % 3.6e6) / 6e4)}<small>m</small></div>
        <div className="kgrid">
          <div><span>Days</span><b>{(s.ms / 8.64e7).toFixed(1)}</b></div>
          <div><span>Weeks</span><b>{(s.ms / 6.048e8).toFixed(1)}</b></div>
          <div><span>Months</span><b>{(s.ms / 2.63e9).toFixed(2)}</b></div>
          <div><span>Years</span><b>{(s.ms / 3.156e10).toFixed(3)}</b></div>
          <div><span>Avg. Flight Time</span><b>{fmtDuration(past.length ? s.ms / past.length : 0)}</b></div>
          <div><span>Longest</span><b>{fmtDuration(s.byTime.length ? arrTime(s.byTime[s.byTime.length - 1]) - depTime(s.byTime[s.byTime.length - 1]) : 0)}</b></div>
        </div>
        <div className="sec" style={{ fontSize: 17, marginTop: 20 }}>Shortest flight</div>
        <Record f={s.byTime[0]} value={s.byTime[0] ? fmtDuration(arrTime(s.byTime[0]) - depTime(s.byTime[0])) : ""} onOpen={onOpen} />
        <div className="sec" style={{ fontSize: 17, marginTop: 20 }}>Longest flight</div>
        <Record f={s.byTime[s.byTime.length - 1]} value={s.byTime.length ? fmtDuration(arrTime(s.byTime[s.byTime.length - 1]) - depTime(s.byTime[s.byTime.length - 1])) : ""} onOpen={onOpen} />
      </Section>

      <Section title="Top Visited Airports" onShare={() => share(`${s.airports.length} airports`)}>
        <div className="bignum">{s.airports.length} <span className="u">total airports</span></div>
        <div className="sec" style={{ fontSize: 15 }}>Each flight counts its two airports once.</div>
        <Bars rows={top(s.airports, "ap")} />
        {moreBtn(s.airports, "ap")}
      </Section>

      <Section title="Top Airlines" onShare={() => share(`${s.airlines.length} airlines`)}>
        <div className="bignum">{s.airlines.length} <span className="u">total airlines</span></div>
        <Bars rows={top(s.airlines, "al")} left={(k) => <AirlineBadge code={k} size={26} />} />
        {moreBtn(s.airlines, "al")}
      </Section>

      <Section title="Top Routes" onShare={() => share(`${s.routes.length} routes`)}>
        <div className="bignum">{s.routes.length} <span className="u">total routes</span></div>
        <div style={{ marginTop: 14 }}>
          {top(s.routes, "rt").map(([k, n]) => (
            <div className="hbar" key={k} style={{ gridTemplateColumns: "84px 1fr 24px" }}><span>{k}</span><span><i style={{ width: `${(n / s.routes[0][1]) * 100}%` }} /></span><span className="n">{n}</span></div>
          ))}
        </div>
        {moreBtn(s.routes, "rt")}
      </Section>

      <Section title="Countries & Territories" onShare={() => share(`${s.countries.length} countries`)}>
        <div className="bignum">{s.countries.length} <span className="u">total</span></div>
        {s.countries.slice(0, more.cc ? 50 : 4).map(([cc, n]) => (
          <div key={cc} style={{ display: "flex", alignItems: "center", gap: 14, padding: "12px 0", borderBottom: "1px solid var(--sep)", fontSize: 18 }}>
            <CountryDot country={cc} size={30} /><span style={{ flex: 1 }}>{COUNTRY_NAME[cc] ?? cc}</span><span className="sec">{n} flight{n > 1 ? "s" : ""}</span>
          </div>
        ))}
        {s.countries.length > 4 && <button className="morelink" onClick={() => setMore({ ...more, cc: !more.cc })}>{more.cc ? "Show Less" : "Show More"}</button>}
        <div className="grid9">
          {regions.map((r) => <div key={r}><span>{r}</span><b>{regionCount(r)}</b></div>)}
        </div>
      </Section>
      <div style={{ height: 60 }} />
    </div>
  );
}

function DelayReport({ flights, initial, years, onClose }: { flights: Flight[]; initial: Period; years: number[]; onClose: () => void }) {
  const c = useChrome();
  const [period, setPeriod] = useState<Period>(initial);
  const past = flights.filter((f) => inPeriod(f, period));
  const s = stats(past);
  const label = period === "all" ? "All-Time" : String(period);
  const pct = past.length ? Math.round((s.late.length / past.length) * 100) : 0;
  const worst = [...past].sort((a, b) => s.lateBy(b) - s.lateBy(a))[0];
  const airlineLate = new Map<string, [number, number, number]>();
  past.forEach((f) => { const v = airlineLate.get(f.airline) ?? [0, 0, 0]; airlineLate.set(f.airline, [v[0] + (s.lateBy(f) >= 15 ? 1 : 0), v[1] + 1, v[2] + Math.max(0, s.lateBy(f))]); });
  const worstAirline = [...airlineLate.entries()].sort((a, b) => b[1][2] - a[1][2])[0];
  const depLate = new Map<string, [number, number]>();
  past.forEach((f) => { const v = depLate.get(f.dep.iata) ?? [0, 0]; depLate.set(f.dep.iata, [v[0] + ((depTime(f) - f.depSched) / 60000 >= 15 ? 1 : 0), v[1] + 1]); });
  const depPct = past.length ? Math.round(([...depLate.values()].reduce((a, v) => a + v[0], 0) / past.length) * 100) : 0;
  const cumulative = past.reduce((a, f) => a + s.lateBy(f), 0);
  const buckets: [string, (m: number) => boolean, string][] = [
    ["Early", (m) => m <= -2, "#1e9e48"], ["On Time", (m) => m > -2 && m < 15, "#34c759"], ["15m Late", (m) => m >= 15 && m < 30, "#ffcc00"],
    ["30m Late", (m) => m >= 30 && m < 45, "#ff9500"], ["45m+ Late", (m) => m >= 45, "#ff3b30"], ["Canceled", () => false, "#c62828"], ["Diverted", () => false, "#8e1b1b"],
  ];
  const lostH = s.lostMin >= 120;
  const flapText = (lostH ? `${Math.round(s.lostMin / 60)}HRS` : `${s.lostMin}MIN`).padEnd(5, " ").slice(0, 5).split("");
  return (
    <div className="fs delay">
      <FsTop title="Delay Report" period={period} years={years} setPeriod={setPeriod} onClose={onClose} onShare={() => c.share(`${label} delay report: ${pct}% of my flights delayed`)} />
      <div className="hero">
        <div style={{ display: "flex", justifyContent: "space-between", borderBottom: "2px solid #e0a03a", paddingBottom: 8, color: "#f5b942", fontSize: 18, fontWeight: 800, gap: 12 }}><span>Window Seat</span><span>{label} Delay Report</span></div>
        <div style={{ font: "800 44px -apple-system, 'Inter Variable', sans-serif", marginTop: 22 }}>{pct}%</div>
        <div style={{ fontSize: 24, fontWeight: 600 }}>My flights delayed</div>
        <div style={{ color: "#ff8a80", fontSize: 16 }}>{s.late.length} of my {past.length} flights arrived 15m or more late</div>
        <div className="flap">{flapText.map((ch, i) => <span key={i} className={i < (lostH ? String(Math.round(s.lostMin / 60)).length : String(s.lostMin).length) ? "on" : ""}>{ch}</span>)}</div>
        <div style={{ fontSize: 24, fontWeight: 600 }}>Lost to Delays</div>
        <div style={{ color: "#ff8a80", fontSize: 16 }}>{s.late.length ? `Delayed flights averaged ${fmtDuration(s.avgLate * 60000)} late` : "No delayed flights"}</div>
        {worst && s.lateBy(worst) > 0 && (
          <>
            <div style={{ fontSize: 24, fontWeight: 600, marginTop: 24 }}>Worst Delay</div>
            <div className="led"><span className="w">{s.lateBy(worst)} MIN</span><span>{worst.airline}{worst.number}</span><span>{worst.dep.iata}-{worst.arr.iata}</span></div>
          </>
        )}
        {worstAirline && worstAirline[1][2] > 0 && (
          <>
            <div style={{ fontSize: 24, fontWeight: 600, marginTop: 24 }}>Worst Airline</div>
            <div style={{ color: "#ff8a80", fontSize: 16 }}>{airlineFor(worstAirline[0]).name} • {fmtDuration(worstAirline[1][2] * 60000)} late in total</div>
            <div className="wairline"><div className="bar" style={{ background: airlineFor(worstAirline[0]).color }}><em>{worstAirline[0]}</em><span>{fmtDuration(worstAirline[1][2] * 60000)}</span></div></div>
          </>
        )}
      </div>

      <Section title="My Performance" onShare={() => c.share(`${fmtDuration(Math.abs(cumulative) * 60000)} ${cumulative > 0 ? "late" : "early"}`)}>
        <div className="bignum">{fmtDuration(Math.abs(cumulative) * 60000)} <span className="u">{cumulative > 0 ? "late" : "early"}</span></div>
        <div className="sec" style={{ fontSize: 18 }}>cumulative arrival performance</div>
        <div className="bars">
          {buckets.map(([l, test, col]) => {
            const n = past.filter((f) => test(s.lateBy(f))).length;
            const v = past.length ? Math.round((n / past.length) * 100) : 0;
            return <><span style={{ fontSize: 17 }}>{l}</span><span className="tr"><i style={{ width: `${v}%`, background: col }} /></span><span className="pc">{v}%</span></>;
          })}
        </div>
      </Section>

      <Section title="Airline Performance" onShare={() => c.share("Airline performance")}>
        <div className="bignum">{pct}% <span className="u">late arrivals</span></div>
        {[...airlineLate.entries()].sort((a, b) => b[1][0] / b[1][1] - a[1][0] / a[1][1]).map(([al, [l, n]]) => (
          <div className="prow" key={al}>
            <div className="h"><AirlineBadge code={al} size={20} />{airlineFor(al).name}<span className="r">{Math.round((l / n) * 100)}%<small>({l}/{n})</small></span></div>
            <div className="tr"><i style={{ width: `${(l / n) * 100}%` }} /></div>
          </div>
        ))}
      </Section>

      <Section title="Airport Performance" onShare={() => c.share("Airport performance")}>
        <div className="bignum">{depPct}% <span className="u">late departures</span></div>
        {[...depLate.entries()].sort((a, b) => b[1][0] / b[1][1] - a[1][0] / a[1][1]).map(([ap, [l, n]]) => (
          <div className="prow" key={ap}>
            <div className="h"><CountryDot country={country(ap)} size={20} />{ap}<span className="r">{Math.round((l / n) * 100)}%<small>({l}/{n})</small></span></div>
            <div className="tr"><i style={{ width: `${(l / n) * 100}%` }} /></div>
          </div>
        ))}
      </Section>

      <Section title="Arrival Delays" onShare={() => c.share(`${s.late.length} arrival delays`)}>
        <div className="bignum">{s.late.length} <span className="u">total</span></div>
        <div className="dlist">
          {[...s.late].sort((a, b) => s.lateBy(b) - s.lateBy(a)).map((f) => (
            <><span style={{ display: "flex", gap: 8, alignItems: "center" }}><AirlineBadge code={f.airline} size={20} />{f.airline} {f.number}</span><span className="d">{fmtDuration(s.lateBy(f) * 60000)}</span><span className="s">{f.dep.iata}-{f.arr.iata}</span><span className="s">{fmtDate(f.depSched, f.dep.tz, { day: "numeric", month: "short", year: "numeric" })}</span></>
          ))}
        </div>
      </Section>
      <div style={{ height: 60 }} />
    </div>
  );
}

