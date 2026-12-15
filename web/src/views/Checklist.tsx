import type { Flight } from "../lib/types";
import { depTime, fmtAgo, fmtDate, fmtTime, phase } from "../lib/flight";
import { actions } from "../lib/store";
import { checkInHours, checkInOpens, checkInUrl, isInternational } from "../lib/monitor";
import { airlineFor } from "../data/airlines";
import { Card } from "../components/UI";
import { IconTile } from "./Parts";
import { Icon } from "../components/Icons";

/** How old the flight's data is. */
export function LastUpdated({ f, now }: { f: Flight; now: number }) {
  const ago = now - f.updatedAt < 60_000 ? "just now" : fmtAgo(now - f.updatedAt);
  return (
    <div className="sec" style={{ fontSize: 13, display: "flex", alignItems: "center", gap: 6, padding: "10px 4px 0", whiteSpace: "nowrap", overflow: "hidden" }}>
      <Icon name="history" size={14} />
      <span>Updated {ago}</span>
    </div>
  );
}

export const canChecklist = (f: Flight, now: number) => ["scheduled", "boarding"].includes(phase(f, now)) && depTime(f) - now < 7 * 86_400_000;

/** Things to do before the flight. Ticks are saved with the flight. */
export function TripChecklist({ f, now }: { f: Flight; now: number }) {
  const opens = checkInOpens(f), tz = f.dep.tz, intl = isInternational(f);
  const leave = f.leave ? depTime(f) - (f.leave.buffer + f.leave.drive) * 60_000 : null;
  const items: { id: string; icon: string; color: string; title: string; detail: string; link?: string }[] = [
    { id: "checkin", icon: "check", color: "#0a84ff", title: "Check In",
      detail: opens > now ? `Usually opens ${fmtDate(opens, tz, { weekday: "short" })} ${fmtTime(opens, tz)}, ${checkInHours(f.airline)}h before` : `Usually open now. Find ${airlineFor(f.airline).name} check-in`,
      link: opens > now ? undefined : checkInUrl(f) },
    { id: "id", icon: intl ? "passport" : "wallet", color: "#5856d6", title: intl ? "Passport" : "Photo ID", detail: intl ? "International flight" : "Domestic flight" },
    { id: "pass", icon: "ticket", color: "#af52de", title: "Boarding Pass", detail: "In your wallet or printed" },
    { id: "bags", icon: "bag", color: "#ff9500", title: "Bags Packed", detail: "Cabin and checked bags" },
    { id: "leave", icon: "car", color: "#30b0c7", title: "Leave for the Airport", detail: leave ? `Leave by ${fmtTime(leave, tz)}` : "Plan it in Time to Leave" },
  ];
  const done = new Set(f.checklist ?? []);
  const toggle = (id: string) => {
    const s = new Set(done);
    if (s.has(id)) s.delete(id); else s.add(id);
    actions.updateFlight(f.id, { checklist: s.size ? [...s].sort() : undefined });
  };
  return (
    <Card style={{ marginTop: 18 }}>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", marginBottom: 4 }}>
        <span className="ctitle">Trip Checklist</span>
        <span className="sec" style={{ fontSize: 14 }}>{items.filter((x) => done.has(x.id)).length} of {items.length}</span>
      </div>
      {items.map((x, n) => {
        const on = done.has(x.id);
        return (
          <div key={x.id} style={{ display: "flex", alignItems: "center", gap: 12, padding: "9px 0", borderTop: n ? "0.5px solid var(--sep)" : undefined }}>
            <button aria-label={on ? `Done: ${x.title}` : x.title} aria-pressed={on} onClick={() => toggle(x.id)}
              style={{ width: 26, height: 26, flex: "none", borderRadius: 13, display: "grid", placeItems: "center", border: on ? "none" : "2px solid var(--ter)", background: on ? "var(--green)" : "none", color: "#fff" }}>
              {on && <Icon name="check" size={16} strokeWidth={3} />}
            </button>
            <IconTile name={x.icon} color={x.color} size={32} />
            <div style={{ flex: 1, minWidth: 0, cursor: "pointer" }} onClick={() => toggle(x.id)}>
              <div style={{ fontSize: 17, fontWeight: 650, textDecoration: on ? "line-through" : undefined, color: on ? "var(--sec)" : undefined }}>{x.title}</div>
              {x.link && !on
                ? <a href={x.link} target="_blank" rel="noreferrer" onClick={(e) => e.stopPropagation()} style={{ color: "var(--blue)", fontSize: 14 }}>{x.detail}</a>
                : <div className="sec" style={{ fontSize: 14 }}>{x.detail}</div>}
            </div>
          </div>
        );
      })}
    </Card>
  );
}
