import type { Flight } from "../lib/types";
import { depTime, fmtDuration } from "../lib/flight";
import { isActive } from "../lib/store";
import { connections, groupTrips } from "../lib/extras";
import { FlightCard, Scaffold, SheetHeader, tint } from "../components/UI";
import { Chevron, Icon, Search as SearchIcon } from "../components/Icons";

/** Upcoming flights only; past flights live in the Passport tab's flight log. */
export function Home({ flights, now, theme, onOpen }: {
  flights: Flight[]; now: number; theme: "light" | "dark"; onOpen: (id: string) => void;
}) {
  const upcoming = flights.filter((f) => isActive(f, now)).sort((a, b) => depTime(a) - depTime(b));
  const share = upcoming.length
    ? upcoming.map((f) => `${f.airline} ${f.number} ${f.dep.city} to ${f.arr.city}`).join("\n")
    : "My Flights";

  return (
    <Scaffold flights={upcoming} now={now} theme={theme} onSelect={onOpen}>
      <SheetHeader title="My Flights" shareText={share} />
      {upcoming.length === 0 ? (
        <div className="empty">
          <b>Let's Fly Somewhere</b>
          <span>Tap <i className="inl"><SearchIcon size={10} /></i> Search to add your next flight</span>
        </div>
      ) : (
        <div className="list flush">
          {groupTrips(upcoming).map((trip) => (
            <div key={trip.id}>
              {trip.flights.map((f, i) => (
                <div key={f.id}>
                  <FlightCard f={f} now={now} divider={i === trip.flights.length - 1} onClick={() => onOpen(f.id)} />
                  {i < trip.flights.length - 1 && (() => {
                    const c = connections(trip)[i];
                    return (
                      <div className="conn-row" style={{ color: tint(c.tone) }}>
                        <span className="grow">{fmtDuration(c.time)} at {c.airport.iata}</span>
                        <Icon name="walk" size={15} strokeWidth={2.2} />
                        <span>{c.tone === "red" ? "At Risk" : c.tone === "orange" ? "Tight" : "Relaxed"}</span>
                        <Chevron size={10} />
                      </div>
                    );
                  })()}
                </div>
              ))}
            </div>
          ))}
        </div>
      )}
    </Scaffold>
  );
}
