import { useEffect, useMemo, useRef, useState, type ReactNode } from "react";
import type { Flight } from "../lib/types";
import { AIRLINES, airlineFor, parseFlightNumber, type Airline } from "../data/airlines";
import { AIRPORTS, airportFor, findAirports, loadAirports, type Airport } from "../data/airports";
import { buildFlight, localDate, place, zonedToUtc } from "../lib/demo";
import { getKey, knownRoute, NoKeyError, searchFlights, searchRoute, SOURCES } from "../lib/api";
import { AirlineBadge } from "../components/AirlineBadge";
import { Card, FlightCard, Sheet } from "../components/UI";
import { Chevron, Close, Icon } from "../components/Icons";
import { arrTime, phase } from "../lib/flight";
import { readPass, type PassLeg } from "../lib/pass";
import { ImportFlights } from "./More";

type Step =
  | { k: "query" }
  | { k: "date"; airline: string; number: string }
  | { k: "results"; airline: string; number: string; date: string }
  | { k: "route"; from?: Airport }
  | { k: "routeDate"; from: Airport; to: Airport }
  | { k: "routeResults"; from: Airport; to: Airport; date: string }
  | { k: "manual"; from?: string; to?: string; date?: string; code?: string; pass?: PassLeg }
  | { k: "import" };

const userTz = () => Intl.DateTimeFormat().resolvedOptions().timeZone;
const COUNTRY_COLORS: Record<string, string> = { AU: "#012169", NZ: "#00247d", US: "#3c3b6e", GB: "#012169", SG: "#ef3340", MY: "#010066", JP: "#bc002d", VN: "#da251d", AE: "#00732f", HK: "#de2910", CN: "#de2910", FR: "#0055a4", DE: "#000", CA: "#d52b1e", IN: "#ff9933", TH: "#2d2a4a", ID: "#ce1126", FJ: "#68bfe5", QA: "#8a1538" };

/** Round "flag" for an airport's country (country code on its main colour). */
export function CountryDot({ country, size = 32 }: { country: string; size?: number }) {
  return <span className="flag" style={{ width: size, height: size, background: COUNTRY_COLORS[country] ?? "#6b7280", fontSize: size * 0.34 }}>{country}</span>;
}

/** Highlights the part of `text` that matches the query in blue. */
function hl(text: string, q: string): ReactNode {
  const i = text.toLowerCase().indexOf(q.toLowerCase());
  if (!q || i < 0) return text;
  return <>{text.slice(0, i)}<mark>{text.slice(i, i + q.length)}</mark>{text.slice(i + q.length)}</>;
}

/** Add Flight sheet: airline/airport/flight → date → tap the flight to add. */
export function AddFlight({ now, recent, onClose, onAdd, onKeys, initialRoute, toast }: {
  toast: (m: string) => void;
  now: number; recent: Flight[]; onClose: () => void; onKeys: () => void; initialRoute?: { from: string; to: string; date: string }; onAdd: (f: Flight, friend: boolean) => void;
}) {
  const [step, setStep] = useState<Step>(() => {
    const a = initialRoute && airportFor(initialRoute.from), b = initialRoute && airportFor(initialRoute.to);
    return a && b ? { k: "routeResults", from: a, to: b, date: initialRoute!.date } : { k: "query" };
  });
  const [q, setQ] = useState("");
  const [friend, setFriend] = useState(false);
  const [calendar, setCalendar] = useState(false);
  const input = useRef<HTMLInputElement>(null);

  const freq = useMemo(() => {
    const al = [...new Set(recent.map((f) => f.airline))].slice(0, 2).map((c) => airlineFor(c));
    const ap = [...new Set(recent.flatMap((f) => [f.dep.iata, f.arr.iata]))].slice(0, 2).map((c) => airportFor(c)).filter(Boolean) as Airport[];
    return {
      airlines: al.length ? al : [airlineFor("QF"), airlineFor("VA")],
      airports: ap.length ? ap : [airportFor("SYD")!, airportFor("MEL")!],
    };
  }, [recent]);

  /** The last flight coming up, or a recent one, when nothing flies back yet. */
  const back = useMemo(() => {
    const mine = recent.filter((f) => phase(f, now) !== "cancelled"), last = mine.filter((f) => arrTime(f) > now - 30 * 86_400_000).sort((a, b) => b.depSched - a.depSched)[0];
    return last && !mine.some((f) => f.dep.iata === last.arr.iata && f.arr.iata === last.dep.iata && f.depSched > last.depSched) ? last : undefined;
  }, [recent]);

  const parsed = parseFlightNumber(q);
  const query = q.trim();
  const matches = useMemo(() => {
    if (!query || parsed) return { airlines: [] as Airline[], airports: [] as Airport[] };
    const s = query.toLowerCase();
    const airlines = AIRLINES.filter((a) => a.name.toLowerCase().includes(s) || a.iata.toLowerCase().startsWith(s) || a.icao.toLowerCase().startsWith(s)).slice(0, 4);
    const airports = findAirports(query);
    return { airlines, airports };
  }, [query]);

  const titleSub: Record<Step["k"], ReactNode> = {
    query: "Enter airline, airport, or flight",
    date: "Enter departure date",
    results: <>Tap flight to add to <button onClick={() => setFriend((v) => !v)}>{friend ? "Friends' Flights" : "My Flights"} <span style={{ display: "inline-block", transform: "rotate(90deg)" }}><Chevron size={11} /></span></button></>,
    route: step.k === "route" && step.from ? `From ${step.from.city}. Enter arrival airport` : "Enter departure airport",
    routeDate: "Enter departure date",
    routeResults: <>Tap flight to add to <button onClick={() => setFriend((v) => !v)}>{friend ? "Friends' Flights" : "My Flights"} <span style={{ display: "inline-block", transform: "rotate(90deg)" }}><Chevron size={11} /></span></button></>,
    manual: "Airports and date are required",
    import: "Boarding pass, file or calendar",
  };

  const pickNumber = (airline: string, number: string) => { setStep({ k: "date", airline, number }); setQ(""); };
  const pickAirline = (a: Airline) => { setQ(a.iata + " "); input.current?.focus(); };
  const pickAirport = (a: Airport) => {
    if (step.k === "route" && step.from) { setStep({ k: "routeDate", from: step.from, to: a }); setQ(""); return; }
    setStep({ k: "route", from: a }); setQ(""); input.current?.focus();
  };
  const submit = () => {
    if (parsed) return pickNumber(parsed.airline, parsed.number);
    if (matches.airlines[0]) return pickAirline(matches.airlines[0]);
    if (matches.airports[0]) return pickAirport(matches.airports[0]);
  };
  const pickDate = (date: string) => {
    if (step.k === "date") setStep({ k: "results", airline: step.airline, number: step.number, date });
    if (step.k === "routeDate") setStep({ k: "routeResults", from: step.from, to: step.to, date });
  };

  const day = (offset: number) => localDate(now + offset * 86_400_000, userTz());
  const fmtDay = (d: string) => new Intl.DateTimeFormat("en-AU", { weekday: "short", day: "numeric", month: "short", timeZone: "UTC" }).format(new Date(d + "T12:00:00Z"));
  const parseDay = (s: string): string | null => {
    const t = s.trim().toLowerCase();
    if (!t) return null;
    if (t === "today") return day(0);
    if (t === "tomorrow") return day(1);
    const wd = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"].findIndex((w) => w.startsWith(t) && t.length >= 3);
    if (wd >= 0) {
      const cur = new Date(day(0) + "T12:00:00Z").getUTCDay();
      return day(((wd - cur + 7) % 7) || 7);
    }
    const m = t.match(/^(\d{1,2})[/.-](\d{1,2})$/);
    if (m) {
      const y = new Date(now).getFullYear();
      const d = `${y}-${m[2].padStart(2, "0")}-${m[1].padStart(2, "0")}`;
      return isNaN(Date.parse(d)) ? null : d < day(-1) ? `${y + 1}${d.slice(4)}` : d;
    }
    return null;
  };

  // Each date picked is one real lookup; nothing is looked up while typing.
  const [found, setFound] = useState<{ loading: boolean; flights: Flight[]; error?: string; noKey?: boolean; route: Airport[] }>({ loading: false, flights: [], route: [] });
  const searchKey = step.k === "results" ? `${step.airline}${step.number}/${step.date}` : step.k === "routeResults" ? `${step.from.iata}-${step.to.iata}/${step.date}` : "";
  const lastKey = useRef("");
  useEffect(() => {
    lastKey.current = searchKey;
    if (step.k !== "results" && step.k !== "routeResults") return;
    const done = (r: Partial<typeof found>) => { if (lastKey.current === searchKey) setFound({ loading: false, flights: [], route: [], ...r }); };
    setFound({ loading: true, flights: [], route: [] });
    (async () => {
      try {
        const flights = step.k === "results" ? await searchFlights(step.airline, step.number, step.date) : await searchRoute(step.from, step.to, step.date);
        done({ flights, route: !flights.length && step.k === "results" ? await knownRoute(step.airline, step.number) : [] });
      } catch (e) {
        const route = step.k === "results" ? await knownRoute(step.airline, step.number) : [];
        done({ error: (e as Error).message, noKey: e instanceof NoKeyError, route });
      }
    })();
  }, [searchKey]);
  const results = found.flights;
  const source = getKey("aerodatabox") ? SOURCES.aerodatabox.name : SOURCES.aviationstack.name;

  const field = (() => {
    if (step.k === "date" || step.k === "results") {
      return (
        <div className="afield">
          <button className="chipf" onClick={() => { setStep({ k: "query" }); setQ(step.airline + " "); }}>{step.airline}</button>
          <button className="chipf" onClick={() => { setStep({ k: "query" }); setQ(step.airline + step.number); }}>{step.number}</button>
          <div className="box">
            {step.k === "results"
              ? <button style={{ fontSize: 18, flex: 1, textAlign: "left" }} onClick={() => setStep({ k: "date", airline: step.airline, number: step.number })}>{fmtDay(step.date)}</button>
              : <input autoFocus value={q} onChange={(e) => setQ(e.target.value)} placeholder="10/5 or Friday" onKeyDown={(e) => { if (e.key === "Enter") { const d = parseDay(q); if (d) { setQ(""); pickDate(d); } } }} />}
          </div>
        </div>
      );
    }
    if (step.k === "routeDate" || step.k === "routeResults") {
      return (
        <div className="afield">
          <button className="chipf" onClick={() => { setStep({ k: "route" }); setQ(""); }}>{step.from.iata}</button>
          <button className="chipf" onClick={() => { setStep({ k: "route", from: step.from }); setQ(""); }}>{step.to.iata}</button>
          <div className="box">
            {step.k === "routeResults"
              ? <button style={{ fontSize: 18, flex: 1, textAlign: "left" }} onClick={() => setStep({ k: "routeDate", from: step.from, to: step.to })}>{fmtDay(step.date)}</button>
              : <input autoFocus value={q} onChange={(e) => setQ(e.target.value)} placeholder="10/5 or Friday" onKeyDown={(e) => { if (e.key === "Enter") { const d = parseDay(q); if (d) { setQ(""); pickDate(d); } } }} />}
          </div>
        </div>
      );
    }
    if (step.k === "manual" || step.k === "import") return null;
    return (
      <div className="afield">
        {step.k === "route" && step.from && <button className="chipf" onClick={() => setStep({ k: "route" })}>{step.from.iata}</button>}
        <div className="box">
          <input ref={input} autoFocus value={q} onChange={(e) => setQ(e.target.value)} onKeyDown={(e) => e.key === "Enter" && submit()}
            placeholder={step.k === "route" ? (step.from ? "Arrival airport, e.g. MEL" : "Departure airport, e.g. SYD") : "Qantas, SYD, or QF1"} />
          {q && <button className="clear" onClick={() => setQ("")} aria-label="Clear"><Close size={8} color="currentColor" /></button>}
        </div>
      </div>
    );
  })();

  const airlineRow = (a: Airline, first: boolean) => (
    <button key={a.iata} className="arow" onClick={() => pickAirline(a)}>
      <span className="ic"><AirlineBadge code={a.iata} size={30} /></span>
      <span className="t"><b>{hl(a.name, query)}</b><span>{a.iata} • {a.icao}</span></span>
      {first && <span className="go">→</span>}
    </button>
  );
  const airportRow = (a: Airport, first: boolean) => (
    <button key={a.iata} className="arow" onClick={() => pickAirport(a)}>
      <span className="ic"><CountryDot country={a.country} /></span>
      <span className="t"><b>{hl(`${a.name}${/intl|international|airport/i.test(a.name) ? "" : ""}`, query)}</b><span>{a.iata} • {a.city}</span></span>
      {first && <span className="go">→</span>}
    </button>
  );
  const dateRows = (
    <>
      {[["Today", 0, "calendarCheck"], ["Tomorrow", 1, "calendarPlus"]].map(([l, o], i) => (
        <button key={l as string} className="arow" onClick={() => pickDate(day(o as number))}>
          <span className="ic"><Icon name="calendar" size={24} /></span>
          <span className="t"><b>{l as string}</b><span>{fmtDay(day(o as number))}</span></span>
          {i === 0 && <span className="go">→</span>}
        </button>
      ))}
      <button className="arow" aria-expanded={calendar} onClick={() => setCalendar(!calendar)}>
        <span className="ic"><Icon name="calendar" size={24} /></span>
        <span className="t"><b>Pick from Calendar</b></span>
        <span style={{ display: "grid", transform: calendar ? "rotate(90deg)" : undefined }}><Chevron size={13} /></span>
      </button>
      {calendar && <MonthPicker today={day(0)} onPick={(d) => { setCalendar(false); setQ(""); pickDate(d); }} />}
    </>
  );

  return (
    <Sheet title="Add Flight" subtitle={titleSub[step.k]} onClose={onClose}>
      {field}

      {step.k === "query" && !query && (
        <>
          {back && <button className="arow" onClick={() => setStep({ k: "routeDate", from: airportFor(back.arr.iata) ?? { ...back.arr, country: "" }, to: airportFor(back.dep.iata) ?? { ...back.dep, country: "" } })}><span className="ic"><Icon name="swap" size={24} /></span><span className="t"><b>Return Flight</b><span>{back.arr.iata} → {back.dep.iata}</span></span><Chevron size={13} /></button>}
          <div className="capsec">FREQUENTLY USED</div>
          {freq.airlines.map((a, i) => airlineRow(a, i === 0))}
          {freq.airports.map((a) => airportRow(a, false))}
          <div className="capsec">MORE</div>
          <button className="arow" onClick={() => setStep({ k: "route" })}><span className="ic"><Icon name="route" size={24} /></span><span className="t"><b>Find by Route</b></span></button>
          <button className="arow" onClick={() => input.current?.focus()}><span className="ic"><Icon name="ticket" size={24} /></span><span className="t"><b>Find by Flight Number</b></span></button>
          <button className="arow" onClick={() => setStep({ k: "import" })}><span className="ic"><Icon name="download" size={24} /></span><span className="t"><b>Import Flights</b><span>Boarding pass, Flighty file or calendar</span></span></button>
          <button className="arow" onClick={() => setStep({ k: "manual" })}><span className="ic"><Icon name="note" size={24} /></span><span className="t"><b>Add Manually</b><span>For flights search can't find</span></span></button>
        </>
      )}

      {(step.k === "query" || step.k === "route") && query && (
        <>
          {parsed && step.k === "query" && (
            <button className="arow hl" onClick={() => pickNumber(parsed.airline, parsed.number)}>
              <span className="ic"><AirlineBadge code={parsed.airline} size={30} /></span>
              <span className="t"><b>{airlineFor(parsed.airline).name} {parsed.number}</b><span>Detected flight number</span></span>
              <span className="go">→</span>
            </button>
          )}
          {step.k === "query" && matches.airlines.map((a, i) => airlineRow(a, i === 0))}
          {matches.airports.map((a, i) => airportRow(a, i === 0 && (step.k === "route" || !matches.airlines.length)))}
          {!parsed && !matches.airlines.length && !matches.airports.length && <div className="sec" style={{ padding: "16px 0" }}>No airlines, airports or flights match "{query}".</div>}
          <div className="linkrow"><span>Something missing?</span><button onClick={() => setStep({ k: "manual" })}><Icon name="plusCircle" size={17} /> Add Manually</button></div>
        </>
      )}

      {step.k === "route" && !query && (
        <>
          <div className="capsec">{step.from ? "ARRIVAL" : "DEPARTURE"}</div>
          {(step.from ? AIRPORTS.filter((a) => a.iata !== step.from!.iata).slice(0, 6) : freq.airports).map((a, i) => airportRow(a, i === 0))}
        </>
      )}

      {(step.k === "date" || step.k === "routeDate") && dateRows}

      {(step.k === "results" || step.k === "routeResults") && (
        <>
          <div className="list flush">
            {results.map((f, i) => <FlightCard key={f.id} f={f} now={now} divider={i < results.length - 1} onClick={() => onAdd(f, friend)} />)}
          </div>
          {found.loading && <div className="sec" style={{ padding: "16px 0" }}>Searching…</div>}
          {found.error && <div style={{ padding: "14px 0", color: found.noKey ? "var(--label)" : "var(--red)" }}>{found.error}</div>}
          {found.noKey && <button className="bigbtn" onClick={onKeys}>Add a Free Key</button>}
          {!found.loading && !found.error && !results.length && <div className="sec" style={{ padding: "16px 0" }}>No flights found on this date.</div>}
          {step.k === "results" && found.route.length > 1 && (
            <>
              <div className="capsec">KNOWN ROUTE</div>
              {found.route.slice(0, -1).map((a, i) => {
                const b = found.route[i + 1];
                return (
                  <button key={i} className="arow" onClick={() => setStep({ k: "manual", from: a.iata, to: b.iata, date: step.date, code: step.airline + step.number })}>
                    <span className="ic"><AirlineBadge code={step.airline} size={30} /></span>
                    <span className="t"><b>{a.city} to {b.city}</b><span>{a.iata} → {b.iata} • Enter the times yourself</span></span>
                    <Chevron size={13} />
                  </button>
                );
              })}
            </>
          )}
          {results.length > 0 && <div className="sec" style={{ fontSize: 13, paddingTop: 12 }}>Flight data: {source}</div>}
          <div className="linkrow"><span>Flight missing?</span><button onClick={() => setStep({ k: "manual" })}><Icon name="plusCircle" size={17} /> Add Manually</button></div>
        </>
      )}

      {step.k === "import" && (
        <div className="stack">
          <PassImport recent={recent} onAdd={(f) => onAdd(f, false)} onManual={(leg) => setStep({ k: "manual", from: leg.from, to: leg.to, date: leg.day, code: leg.airline + leg.number, pass: leg })} />
          <Card><div style={{ fontSize: 20, fontWeight: 600, marginBottom: 8 }}>Flight History</div><ImportFlights toast={toast} exporting={false} /></Card>
          <button className="bigbtn" style={{ background: "var(--field)", color: "var(--label)" }} onClick={() => setStep({ k: "query" })}>Back to Search</button>
        </div>
      )}
      {step.k === "manual" && <Manual now={now} initial={step} onAdd={(f) => onAdd(f, friend)} onBack={() => setStep({ k: "query" })} />}
    </Sheet>
  );
}

/** One month at a time. The browser's own date field only opens from a small icon on computers, so this replaces it. */
function MonthPicker({ today, onPick }: { today: string; onPick: (date: string) => void }) {
  const [at, setAt] = useState(() => ({ y: +today.slice(0, 4), m: +today.slice(5, 7) - 1 }));
  const move = (n: number) => setAt(({ y, m }) => { const d = new Date(Date.UTC(y, m + n, 1)); return { y: d.getUTCFullYear(), m: d.getUTCMonth() }; });
  const first = new Date(Date.UTC(at.y, at.m, 1)), days = new Date(Date.UTC(at.y, at.m + 1, 0)).getUTCDate();
  // Weeks start on Monday.
  const gap = (first.getUTCDay() + 6) % 7, iso = (d: number) => new Date(Date.UTC(at.y, at.m, d)).toISOString().slice(0, 10);
  const name = (d: number) => new Intl.DateTimeFormat("en-AU", { weekday: "long", day: "numeric", month: "long", year: "numeric", timeZone: "UTC" }).format(Date.UTC(at.y, at.m, d));
  return (
    <div className="monthpick">
      <div className="mhead">
        <button onClick={() => move(-1)} aria-label="Previous month"><span style={{ display: "grid", transform: "rotate(180deg)" }}><Chevron size={14} /></span></button>
        <b aria-live="polite">{new Intl.DateTimeFormat("en-AU", { month: "long", year: "numeric", timeZone: "UTC" }).format(first)}</b>
        <button onClick={() => move(1)} aria-label="Next month"><Chevron size={14} /></button>
      </div>
      <div className="mgrid">
        {["M", "T", "W", "T", "F", "S", "S"].map((d, i) => <span key={i}>{d}</span>)}
        {Array.from({ length: days }, (_, i) => i + 1).map((d) => (
          <button key={d} className={iso(d) === today ? "today" : iso(d) < today ? "past" : ""} style={d === 1 ? { gridColumnStart: gap + 1 } : undefined} aria-label={name(d)} onClick={() => onPick(iso(d))}>{d}</button>
        ))}
      </div>
    </div>
  );
}

/** Finds the flight on a boarding pass picture, then adds it or saves its seat and booking code. */
function PassImport({ recent, onAdd, onManual }: { recent: Flight[]; onAdd: (f: Flight) => void; onManual: (leg: PassLeg) => void }) {
  const [legs, setLegs] = useState<PassLeg[]>([]);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState("");
  const read = async (file?: File) => {
    if (!file) return;
    setBusy(true); setMsg("");
    try {
      await loadAirports();
      const found = await readPass(file);
      setLegs(found);
      if (!found.length) setMsg("No boarding pass barcode found. Try a sharper picture with the whole code in it.");
    } catch { setMsg("Couldn't read this picture. The barcode reader needs a connection the first time."); } finally { setBusy(false); }
  };
  const details = (l: PassLeg) => ({ ...(l.seat ? { seat: l.seat } : {}), ...(l.booking ? { booking: l.booking } : {}), ...(l.cabin ? { cabin: l.cabin } : {}) });
  const saved = (l: PassLeg) => recent.find((f) => f.airline === l.airline && f.number === l.number && f.dep.iata === l.from && localDate(f.depSched, f.dep.tz) === l.day);
  const add = async (l: PassLeg) => {
    const old = saved(l);
    if (old) return onAdd({ ...old, ...details(l) });
    setBusy(true);
    const f = (await searchFlights(l.airline, l.number, l.day).catch(() => [])).find((x) => x.dep.iata === l.from && x.arr.iata === l.to);
    setBusy(false);
    if (f) onAdd({ ...f, ...details(l) }); else onManual(l);
  };
  const pick = (label: string, icon: string, camera: boolean) => <label><Icon name={icon} size={17} /> {label}<input type="file" accept="image/*" {...(camera ? { capture: "environment" as const } : {})} style={{ display: "none" }} onChange={(e) => { read(e.target.files?.[0]); e.target.value = ""; }} /></label>;
  return (
    <Card>
      <div style={{ fontSize: 20, fontWeight: 600, marginBottom: 8 }}>Boarding Pass</div>
      <span className="sec">The barcode holds the flight, date, seat and booking code. It is read in this browser.</span>
      <div className="optchips">{pick("Choose Photo or Screenshot", "ticket", false)}{pick("Use Camera", "camera", true)}</div>
      {busy && <div className="sec" style={{ marginTop: 12 }}>Reading…</div>}
      {msg && <div style={{ marginTop: 12 }}>{msg}</div>}
      {legs.map((l) => (
        <div key={l.airline + l.number + l.day} style={{ marginTop: 14 }}>
          <div className="regular"><AirlineBadge code={l.airline} size={34} /><b>{l.airline} {l.number} {l.from} → {l.to}</b></div>
          <div className="sec">{[new Intl.DateTimeFormat("en-AU", { weekday: "short", day: "numeric", month: "short", year: "numeric", timeZone: "UTC" }).format(new Date(l.day + "T12:00:00Z")), l.seat && `Seat ${l.seat}`, l.booking].filter(Boolean).join(" • ")}</div>
          <button className="bigbtn" style={{ height: 46, fontSize: 16, marginTop: 10 }} disabled={busy} onClick={() => add(l)}>{saved(l) ? "Save Seat and Booking Code" : "Add Flight"}</button>
        </div>
      ))}
    </Card>
  );
}

/** Flights search can't find: airports and date are required; arrival is estimated from the distance. */
function Manual({ now, initial, onBack, onAdd }: { now: number; initial: { from?: string; to?: string; date?: string; code?: string; pass?: PassLeg }; onBack: () => void; onAdd: (f: Flight) => void }) {
  const [from, setFrom] = useState(initial.from ?? "");
  const [to, setTo] = useState(initial.to ?? "");
  const [date, setDate] = useState(initial.date ?? localDate(now, userTz()));
  const [time, setTime] = useState("09:00");
  const [code, setCode] = useState(initial.code ?? "");
  const [error, setError] = useState("");
  const save = async () => {
    await loadAirports();
    const a = airportFor(from.trim()), b = airportFor(to.trim());
    if (!a || !b) { setError(`Airport ${!a ? from.toUpperCase() : to.toUpperCase()} not found. Use its 3-letter code.`); return; }
    if (a.iata === b.iata) { setError("Departure and arrival airports are the same."); return; }
    const dep = zonedToUtc(date, time, a.tz);
    const p = parseFlightNumber(code);
    const f = buildFlight(p?.airline ?? "ZZ", p?.number ?? `${a.iata}${b.iata}`, place(a), place(b), dep,
      { source: "manual", depEst: dep, depGate: undefined, arrGate: undefined, baggage: undefined, depTerminal: undefined, arrTerminal: undefined, aircraftReg: undefined, aircraftModel: undefined });
    onAdd({ ...f, arrEst: f.arrSched, id: `manual-${f.id}`, seat: initial.pass?.seat, booking: initial.pass?.booking, cabin: initial.pass?.cabin });
  };
  const row = (label: string, node: ReactNode) => <label className="arow" style={{ borderBottom: "1px solid var(--sep)" }}><span className="t"><b>{label}</b></span>{node}</label>;
  const inp: React.CSSProperties = { background: "none", border: 0, outline: 0, textAlign: "right", fontSize: 17, color: "var(--sec)", width: "50%" };
  return (
    <>
      {initial.pass && <div className="sec" style={{ marginBottom: 8 }}>A boarding pass doesn't hold the departure time. Enter it below.</div>}
      {row("From", <input style={inp} value={from} onChange={(e) => setFrom(e.target.value.toUpperCase())} placeholder="SYD" maxLength={3} />)}
      {row("To", <input style={inp} value={to} onChange={(e) => setTo(e.target.value.toUpperCase())} placeholder="MEL" maxLength={3} />)}
      {row("Date", <input style={inp} type="date" onClick={(e) => { try { e.currentTarget.showPicker(); } catch { /* typed instead */ } }} value={date} onChange={(e) => setDate(e.target.value)} />)}
      {row("Departs (local)", <input style={inp} type="time" onClick={(e) => { try { e.currentTarget.showPicker(); } catch { /* typed instead */ } }} value={time} onChange={(e) => setTime(e.target.value)} />)}
      {row("Flight number", <input style={inp} value={code} onChange={(e) => setCode(e.target.value.toUpperCase())} placeholder="Optional" />)}
      {error && <div style={{ color: "var(--red)", marginTop: 10 }}>{error}</div>}
      <button className="bigbtn" style={{ marginTop: 18 }} disabled={from.length < 3 || to.length < 3} onClick={save}>Add Flight</button>
      <button className="bigbtn" style={{ marginTop: 10, background: "var(--field)", color: "var(--label)" }} onClick={onBack}>Back to Search</button>
      <div className="sec" style={{ fontSize: 14, textAlign: "center", marginTop: 10 }}>The arrival time is estimated from the distance. Flights added by hand don't update live.</div>
    </>
  );
}
