import { useMemo, useState } from "react";
import type { Flight } from "../lib/types";
import { parseFlightNumber, airlineFor } from "../data/airlines";
import { buildFlight, demoSearch, localDate, place } from "../lib/demo";
import { airportFor } from "../data/airports";
import { actions } from "../lib/store";
import { AirlineBadge } from "../components/AirlineBadge";
import { FlightCard, SectionTitle, Switch } from "../components/UI";
import { fmtTime, relDay } from "../lib/flight";
import { Icon } from "../components/Icons";

const POPULAR = ["QF1", "QF11", "VA815", "NZ104", "EK413", "SQ222"];

/** Search tab: type a flight number in the glass field at the bottom. */
export function Search({ query, now, onAdd }: { query: string; now: number; onAdd: (f: Flight) => void }) {
  const [day, setDay] = useState(0);
  const [picked, setPicked] = useState<Flight | null>(null);
  const [manual, setManual] = useState(false);
  const days = [0, 1, 2, 3, 4, 5, 6].map((d) => now + d * 86_400_000);
  const parsed = parseFlightNumber(query);
  const results = useMemo(
    () => (parsed ? demoSearch(parsed.airline, parsed.number, localDate(days[day], Intl.DateTimeFormat().resolvedOptions().timeZone)).slice(0, 1) : []),
    [query, day],
  );

  if (manual) return <Manual now={now} prefill={parsed ? parsed.airline + parsed.number : ""} onBack={() => setManual(false)} onAdd={onAdd} />;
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
              <div key={f.id} className="tile" style={{ padding: "4px 12px" }}><FlightCard f={f} now={now} onClick={() => setPicked(f)} divider={false} /></div>
            ))}
          </div>
        </>
      )}
      <button className="btn glass full" style={{ marginTop: 16 }} onClick={() => setManual(true)}>Can't find it? Add manually</button>
    </div>
  );
}

/** Flights search can't find: airports and date are required; arrival is estimated from the distance. */
function Manual({ now, prefill, onBack, onAdd }: { now: number; prefill: string; onBack: () => void; onAdd: (f: Flight) => void }) {
  const [from, setFrom] = useState("");
  const [to, setTo] = useState("");
  const [date, setDate] = useState(localDate(now, Intl.DateTimeFormat().resolvedOptions().timeZone));
  const [time, setTime] = useState("09:00");
  const [code, setCode] = useState(prefill);
  const [error, setError] = useState("");
  const save = () => {
    const a = airportFor(from.trim()), b = airportFor(to.trim());
    if (!a || !b) { setError(`Airport ${!a ? from.toUpperCase() : to.toUpperCase()} not found. Use its 3-letter code.`); return; }
    if (a.iata === b.iata) { setError("Departure and arrival airports are the same."); return; }
    const [y, m, d] = date.split("-").map(Number);
    const [hh, mm] = time.split(":").map(Number);
    // Local time at the departure airport: find the UTC instant whose local clock reads y-m-d hh:mm.
    const guess = Date.UTC(y, m - 1, d, hh, mm);
    const parts = new Intl.DateTimeFormat("en-US", { timeZone: a.tz, hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit" }).formatToParts(guess);
    const g = (t: string) => Number(parts.find((p) => p.type === t)?.value);
    const offset = Date.UTC(g("year"), g("month") - 1, g("day"), g("hour"), g("minute")) - guess;
    const dep = guess - offset;
    const p = parseFlightNumber(code);
    const f = buildFlight(p?.airline ?? "ZZ", p?.number ?? `${a.iata}${b.iata}`, place(a), place(b), dep,
      { depEst: dep, depGate: undefined, arrGate: undefined, baggage: undefined, depTerminal: undefined, arrTerminal: undefined, aircraftReg: undefined, aircraftModel: undefined });
    onAdd({ ...f, arrEst: f.arrSched, id: `manual-${f.id}` });
  };
  return (
    <div className="screen" style={{ overflowY: "auto", padding: "64px 18px 180px" }}>
      <button className="gbtn glass" onClick={onBack} aria-label="Back"><Icon name="back" size={20} strokeWidth={2.4} /></button>
      <h1 className="title" style={{ marginTop: 10 }}>Add manually</h1>
      <div className="subtitle" style={{ marginBottom: 12 }}>Airports and date are required</div>
      <div className="tile rows">
        <label className="row"><span className="grow">From</span><input value={from} onChange={(e) => setFrom(e.target.value.toUpperCase())} placeholder="SYD" maxLength={3} /></label>
        <label className="row"><span className="grow">To</span><input value={to} onChange={(e) => setTo(e.target.value.toUpperCase())} placeholder="MEL" maxLength={3} /></label>
        <label className="row"><span className="grow">Date</span><input type="date" value={date} onChange={(e) => setDate(e.target.value)} /></label>
        <label className="row"><span className="grow">Departs (local)</span><input type="time" value={time} onChange={(e) => setTime(e.target.value)} /></label>
        <label className="row"><span className="grow">Flight number</span><input value={code} onChange={(e) => setCode(e.target.value.toUpperCase())} placeholder="Optional" /></label>
      </div>
      {error && <div className="tile" style={{ color: "var(--red)", marginTop: 10 }}>{error}</div>}
      <button className="btn primary full" style={{ marginTop: 16 }} disabled={from.length < 3 || to.length < 3} onClick={save}>Add Flight</button>
      <div className="sec" style={{ fontSize: 13, textAlign: "center", marginTop: 10 }}>The arrival time is estimated from the distance. Flights added by hand don't update live.</div>
    </div>
  );
}

function Confirm({ f, now, onBack, onAdd }: { f: Flight; now: number; onBack: () => void; onAdd: (f: Flight) => void }) {
  const [seat, setSeat] = useState("");
  const [booking, setBooking] = useState("");
  const [notify, setNotify] = useState(true);
  const [live, setLive] = useState(true);
  const [friend, setFriend] = useState(false);
  const [name, setName] = useState("");
  return (
    <div className="screen" style={{ overflowY: "auto", padding: "64px 18px 180px" }}>
      <button className="gbtn glass" onClick={onBack} aria-label="Back"><Icon name="back" size={20} strokeWidth={2.4} /></button>
      <h1 className="title" style={{ marginTop: 10 }}>Add {f.airline} {f.number}</h1>
      <div className="subtitle" style={{ marginBottom: 12 }}>{new Intl.DateTimeFormat("en-AU", { weekday: "long", day: "numeric", month: "long", timeZone: f.dep.tz }).format(f.depSched)}</div>
      <div className="tile" style={{ padding: "4px 12px" }}><FlightCard f={f} now={now} divider={false} /></div>
      <div className="segctl" style={{ marginTop: 12 }}>
        <button className={!friend ? "on" : ""} onClick={() => setFriend(false)}>My Flight</button>
        <button className={friend ? "on" : ""} onClick={() => setFriend(true)}>Friend's Flight</button>
      </div>
      {friend ? (
        <>
          <div className="tile rows" style={{ marginTop: 10 }}>
            <label className="row"><span className="grow">Friend</span><input value={name} onChange={(e) => setName(e.target.value)} placeholder="Name" /></label>
          </div>
          <button className="btn primary full" style={{ marginTop: 16 }}
            onClick={() => { actions.addFriend({ id: "f" + Date.now(), name: name.trim() || "Friend", color: ["#FF9F0A", "#BF5AF2", "#64D2FF", "#FF375F"][Date.now() % 4], flight: f }); onBack(); }}>
            Add Friend's Flight
          </button>
          <div className="sec" style={{ fontSize: 13, textAlign: "center", marginTop: 10 }}>Friends' flights appear under Friends and don't count in your Passport.</div>
        </>
      ) : (<>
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
      </>)}
    </div>
  );
}
