import { useEffect, useState } from "react";
import type { Place } from "../lib/types";
import { delayTone, fmtTime, toneColor } from "../lib/flight";
import { automaticBoard, HOURS_BACK, recentDelay, savedBoard, score, type Board } from "../lib/board";
import { Card } from "../components/UI";
import { Icon } from "../components/Icons";

/** A white symbol on a coloured tile, in front of a card's title. */
export const IconTile = ({ name, color, size = 38 }: { name: string; color: string; size?: number }) => (
  <span className="itile" style={{ width: size, height: size, borderRadius: size * 0.28, background: color }}><Icon name={name} size={size * 0.56} color="#fff" strokeWidth={2.4} /></span>
);

/** An airport on this flight and how it is running: on time, late and cancelled, loaded by itself. */
export function AirportStatus({ pl, arriving, delay, live, onOpen }: { pl: Place; arriving: boolean; delay: number; live: boolean; onOpen: () => void }) {
  const [board, setBoard] = useState<Board | null>(() => savedBoard(pl.iata));
  // Past flights only show what is already saved.
  useEffect(() => { if (live) automaticBoard(pl).then((b) => { if (b) setBoard(b); }); }, [pl.iata, live]);
  const list = board ? (arriving ? board.arrivals : board.departures) : [];
  const side = board && recentDelay(board, list), s = board && score(board, list);
  const tone = side ? side.tone : delayTone(delay);
  const text = side ? (side.tone === "green" ? "Normal Operations" : `${side.word} Delays`) : tone === "green" ? "This flight is on time" : "Delays on this flight";
  const pc = (n: number) => `${Math.round((n / Math.max(1, s!.total)) * 100)}%`;
  return (
    <Card onClick={onOpen}>
      <div className="gk">
        <IconTile name={arriving ? "landing" : "takeoff"} color={toneColor[tone]} />
        <div style={{ flex: 1 }}><b>{pl.iata} {arriving ? "Arrivals" : "Departures"}</b><span style={{ color: toneColor[tone], fontWeight: 700 }}>{text}</span></div>
        <span style={{ fontSize: 22, color: "var(--ter)" }}>›</span>
      </div>
      {board && s && s.total > 0 && <>
        <div className="kv3" style={{ marginTop: 12 }}>
          <div><span>On time</span><b>{pc(s.onTime)}</b></div><div><span>Late 15m+</span><b>{pc(s.late)}</b></div><div><span>Cancelled</span><b>{pc(s.cancelled)}</b></div>
        </div>
        <div className="scorebar">{([[s.onTime, "var(--green)"], [s.late, "var(--red)"], [s.cancelled, "var(--sec)"]] as [number, string][]).map(([n, c], i) => n > 0 && <i key={i} style={{ flex: n, background: c }} />)}</div>
        <div className="sec" style={{ fontSize: 13, marginTop: 8 }}>{s.total} flights in the {HOURS_BACK} hours to {fmtTime(board.at, pl.tz)} local time</div>
      </>}
    </Card>
  );
}
