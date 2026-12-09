import { useId, useMemo } from "react";
import { buildProfile, profileKey, type Fill } from "../aircraft/profiles";

// Side view of the aircraft model, drawn to its real proportions (see aircraft/profiles.ts),
// white with the airline's colour on the fin. The iPhone app draws the same generated shapes.

export function AircraftArt({ model, tail = "#3a7bd5", width = 300, label }: { model?: string | null; tail?: string; width?: number; label?: string; airline?: string }) {
  const p = useMemo(() => buildProfile(profileKey(model)), [model]);
  const id = useId().replace(/:/g, "");
  const [x, y, w, h] = p.viewBox;
  const fill = (f: Fill) => ({
    skin: `url(#${id}skin)`, belly: `url(#${id}belly)`, engine: `url(#${id}eng)`, engineDark: "#59606b",
    wing: `url(#${id}wing)`, tail, tailShade: "rgba(0,0,0,0.14)", glass: "#2a313b", line: "rgba(70,76,86,0.35)", prop: "rgba(55,61,70,0.42)", none: "none",
  })[f];
  const stroke = (s?: string) => (s === "outline" ? "#9aa1ab" : s === "door" ? "#a9b0ba" : s === "tail" ? "rgba(0,0,0,0.25)" : "none");
  return (
    <svg viewBox={`${x} ${y} ${w} ${h}`} role="img" aria-label={label ?? p.name}
      style={{ display: "block", width: "100%", maxWidth: width, height: "auto", aspectRatio: `${w} / ${h}` }}>
      <defs>
        <linearGradient id={`${id}skin`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#ffffff" /><stop offset="0.45" stopColor="#f3f5f7" /><stop offset="0.8" stopColor="#dde1e6" /><stop offset="1" stopColor="#c3c8cf" />
        </linearGradient>
        <linearGradient id={`${id}belly`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#e3e6ea" /><stop offset="1" stopColor="#b9bec6" />
        </linearGradient>
        <linearGradient id={`${id}eng`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#f2f4f6" /><stop offset="0.5" stopColor="#d9dde2" /><stop offset="1" stopColor="#a9afb8" />
        </linearGradient>
        <linearGradient id={`${id}wing`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#d2d6dc" /><stop offset="1" stopColor="#a3a9b2" />
        </linearGradient>
      </defs>
      {p.shapes.map((s, i) => (
        <path key={i} d={s.d} fill={fill(s.fill)} stroke={stroke(s.stroke)} strokeWidth={s.sw ?? 0} strokeLinejoin="round" />
      ))}
    </svg>
  );
}
