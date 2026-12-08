import { useMemo, useState } from "react";
import type { Flight } from "../lib/types";
import { parseFlightNumber, airlineFor } from "../data/airlines";
import { demoSearch, localDate } from "../lib/demo";
import { AirlineBadge } from "../components/AirlineBadge";
import { FlightCard, SectionTitle, Switch } from "../components/UI";
import { fmtTime, relDay } from "../lib/flight";
import { Icon } from "../components/Icons";

const POPULAR = ["QF1", "QF11", "VA815", "NZ104", "EK413", "SQ222"];

/** Search tab: type a flight number in the glass field at the bottom. */
export function Search({ query, now, onAdd }: { query: string; now: number; onAdd: (f: Flight) => void }) {
  const [day, setDay] = useState(0);
  const [picked, setPicked] = useState<Flight | null>(null);
  const days = [0, 1, 2, 3, 4, 5, 6].map((d) => now + d * 86_400_000);
  const parsed = parseFlightNumber(query);
  const results = useMemo(
    () => (parsed ? demoSearch(parsed.airline, parsed.number, localDate(days[day], Intl.DateTimeFormat().resolvedOptions().timeZone)).slice(0, 1) : []),
    [query, day],
  );

  if (picked) return <Confirm f={picked} now={now} onBack={() => setPicked(null)} onAdd={onAdd} />;

  return (
    <div className="screen" style={{ overflowY: "auto", padding: "70px 18px 180px" }}>
      <h1 className="title">Add a flight</h1>
      <div className="subtitle">Search any flight number</div>
      <div className="chips" style={{ marginTop: 12 }}>
        {days.map((d, i) => (
          <button key={i} className={`chip ${i === day ? "on" : "glass"}`} onClick={() => setDay(i)}>
            {i === 0 ? "Today" : i === 1 ? "Tomorrow" : new Intl.DateTimeFormat("en-AU", { weekday: "short", day: "numeric" }).format(d)}
          </button>
        ))}
      </div>
      {!query && (
        <>
          <SectionTitle>Popular from Australia</SectionTitle>
          <div className="grid2">
            {POPULAR.map((s) => (
              <button key={s} className="tile press" style={{ display: "flex", gap: 10, alignItems: "center", padding: 12, borderRadius: 20 }}
                onClick={() => window.dispatchEvent(new CustomEvent("ws-search", { detail: s }))}>
                <AirlineBadge code={s.slice(0, 2)} size={30} /><b>{s}</b>
              </button>
            ))}
          </div>
        </>
      )}
      {query && !parsed && <div className="tile sec" style={{ marginTop: 12 }}>Try an airline code and a number, like QF11 or VA815.</div>}
      {parsed && (
        <>
          <SectionTitle>{airlineFor(parsed.airline).name} {parsed.airline} {parsed.number}</SectionTitle>
          <div className="list">
            {results.map((f) => (
              <button key={f.id} className="tile press" style={{ display: "flex", gap: 12, alignItems: "center" }} onClick={() => setPicked(f)}>
                <AirlineBadge code={f.airline} size={38} />
                <div style={{ flex: 1 }}>
                  <div style={{ font: "600 18px var(--rounded)" }}>{f.dep.iata}  →  {f.arr.iata}</div>
                  <div className="sec" style={{ fontSize: 13 }}>{relDay(f.depSched, f.dep.tz, now)} · {fmtTime(f.depSched, f.dep.tz)} → {fmtTime(f.arrSched, f.arr.tz)}</div>
                </div>
                <span style={{ color: "var(--blue)", display: "grid" }}><Icon name="plusCircle" size={26} /></span>
              </button>
            ))}
          </div>
        </>
      )}
    </div>
  );
}

function Confirm({ f, now, onBack, onAdd }: { f: Flight; now: number; onBack: () => void; onAdd: (f: Flight) => void }) {
  const [seat, setSeat] = useState("");
  const [booking, setBooking] = useState("");
  const [notify, setNotify] = useState(true);
  const [live, setLive] = useState(true);
  return (
    <div className="screen" style={{ overflowY: "auto", padding: "64px 18px 180px" }}>
      <button className="gbtn glass" onClick={onBack} aria-label="Back"><Icon name="back" size={20} strokeWidth={2.4} /></button>
      <h1 className="title" style={{ marginTop: 10 }}>Add {f.airline} {f.number}</h1>
      <div className="subtitle" style={{ marginBottom: 12 }}>{new Intl.DateTimeFormat("en-AU", { weekday: "long", day: "numeric", month: "long", timeZone: f.dep.tz }).format(f.depSched)}</div>
      <FlightCard f={f} now={now} />
      <SectionTitle>Your trip</SectionTitle>
      <div className="tile rows">
        <label className="row"><span className="grow">Seat</span><input value={seat} onChange={(e) => setSeat(e.target.value)} placeholder="Add" /></label>
        <label className="row"><span className="grow">Booking</span><input value={booking} onChange={(e) => setBooking(e.target.value)} placeholder="Add" /></label>
        <div className="row"><span className="grow">Notifications</span><Switch on={notify} onChange={setNotify} /></div>
        <div className="row"><span className="grow">Live Activity</span><Switch on={live} onChange={setLive} /></div>
      </div>
      <button className="btn primary full" style={{ marginTop: 16 }}
        onClick={() => onAdd({ ...f, seat: seat.trim() || undefined, booking: booking.trim().toUpperCase() || undefined, notify, liveActivity: live })}>
        Add Flight
      </button>
      <div className="sec" style={{ fontSize: 13, textAlign: "center", marginTop: 10 }}>Demo flight: it boards, takes off and lands on schedule.</div>
    </div>
  );
}
