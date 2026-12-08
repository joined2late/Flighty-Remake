import { useState } from "react";
import type { Flight } from "../lib/types";
import { arrTime, depTime, fmtDuration } from "../lib/flight";
import { isActive } from "../lib/store";
import { connections, groupTrips } from "../lib/extras";
import { FlightCard, Scaffold, SectionTitle, tint } from "../components/UI";
import { Gear, Icon, Plus } from "../components/Icons";

export function Home({ flights, now, theme, onOpen, onAdd, onSettings, onExpand }: {
  flights: Flight[]; now: number; theme: "light" | "dark";
  onOpen: (id: string) => void; onAdd: () => void; onSettings: () => void; onExpand: () => void;
}) {
  const [section, setSection] = useState<"upcoming" | "past">("upcoming");
  const upcoming = flights.filter((f) => isActive(f, now)).sort((a, b) => depTime(a) - depTime(b));
  const past = flights.filter((f) => !isActive(f, now)).sort((a, b) => depTime(b) - depTime(a));
  const months = new Map<string, Flight[]>();
  for (const f of past) {
    const key = new Intl.DateTimeFormat("en-AU", { month: "long", year: "numeric", timeZone: f.dep.tz }).format(depTime(f));
    months.set(key, [...(months.get(key) ?? []), f]);
  }

  return (
    <Scaffold flights={section === "upcoming" ? upcoming : past.slice(0, 30)} now={now} theme={theme}
      mode={section === "upcoming" ? "active" : "history"} onSelect={onOpen} onExpand={onExpand}>
      <div className="header">
        <div className="grow">
          <h1 className="title">My Flights</h1>
          <div className="subtitle">{upcoming.length ? `${upcoming.length} upcoming` : "No upcoming flights"}</div>
        </div>
        <button className="gbtn glass" onClick={onSettings} aria-label="Settings"><Gear size={20} /></button>
        <button className="gbtn prominent" onClick={onAdd} aria-label="Add flight"><Plus size={18} /></button>
      </div>
      <div className="segctl">
        <button className={section === "upcoming" ? "on" : ""} onClick={() => setSection("upcoming")}>Upcoming</button>
        <button className={section === "past" ? "on" : ""} onClick={() => setSection("past")}>Past</button>
      </div>

      {section === "upcoming" && (
        <div className="list">
          {upcoming.length === 0 && (
            <div className="tile" style={{ textAlign: "center", padding: 26 }}>
              <div style={{ display: "grid", placeItems: "center", color: "var(--blue)" }}><Icon name="takeoff" size={36} /></div>
              <div style={{ fontWeight: 600, marginTop: 6 }}>No upcoming flights</div>
              <div className="sec" style={{ fontSize: 15, margin: "4px 0 12px" }}>Add a flight number to start tracking it.</div>
              <button className="btn primary" onClick={onAdd} style={{ display: "inline-flex", alignItems: "center", gap: 6 }}><Plus size={14} /> Add Flight</button>
            </div>
          )}
          {groupTrips(upcoming).map((trip) =>
            trip.flights.length === 1 ? (
              <FlightCard key={trip.id} f={trip.flights[0]} now={now} onClick={() => onOpen(trip.flights[0].id)} />
            ) : (
              <div key={trip.id} className="list">
                <div style={{ display: "flex", justifyContent: "space-between", padding: "0 6px", fontSize: 15 }}>
                  <b>{trip.flights[0].dep.city} to {trip.flights[trip.flights.length - 1].arr.city}</b>
                  <span className="sec">{trip.flights.length} flights · {fmtDuration(arrTime(trip.flights[trip.flights.length - 1]) - depTime(trip.flights[0]))}</span>
                </div>
                {trip.flights.map((f, i) => (
                  <div key={f.id} className="list">
                    <FlightCard f={f} now={now} onClick={() => onOpen(f.id)} />
                    {i < trip.flights.length - 1 && (() => {
                      const c = connections(trip)[i];
                      return (
                        <div style={{ display: "flex", gap: 10, alignItems: "center", padding: "0 6px" }}>
                          <span style={{ color: tint(c.tone), width: 34, display: "grid", placeItems: "center" }}><Icon name="swap" size={18} /></span>
                          <div>
                            <div style={{ fontWeight: 600, fontSize: 15 }}>{fmtDuration(c.time)} connection in {c.airport.city}</div>
                            <div style={{ fontSize: 12, color: tint(c.tone) }}>{c.verdict}</div>
                          </div>
                        </div>
                      );
                    })()}
                  </div>
                ))}
              </div>
            ),
          )}
        </div>
      )}

      {section === "past" && (
        <>
          {past.length === 0 && <div className="tile sec" style={{ textAlign: "center", padding: 26 }}>Flights you've taken appear here.</div>}
          {[...months.entries()].map(([month, list]) => (
            <div key={month}>
              <SectionTitle trailing={String(list.length)}>{month}</SectionTitle>
              <div className="list">{list.map((f) => <FlightCard key={f.id} f={f} now={now} onClick={() => onOpen(f.id)} />)}</div>
            </div>
          ))}
        </>
      )}
    </Scaffold>
  );
}
