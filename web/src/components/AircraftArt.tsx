import { useId, useMemo } from "react";
import { buildProfile, profileKey, type Fill } from "../aircraft/profiles";

// Side view of the aircraft model, drawn to its real proportions (see aircraft/profiles.ts),
// white with the airline's colour on the fin. The iPhone app draws the same generated shapes.

export function AircraftArt({ model, tail = "#3a7bd5", width = 300, label }: { model?: string | null; tail?: string; width?: number; label?: string; airline?: string }) {
  const p = useMemo(() => buildProfile(profileKey(model)), [model]);
  const id = useId().replace(/:/g, "");
  const [x, y, w, h] = p.viewBox;
  const fill = (f: Fill) => ({
    skin: `url(#${id}skin)`, belly: `url(#${id}belly)`, engine: `url(#${id}eng)`, engineDark: "#3d434c", engineCore: `url(#${id}core)`,
    lip: `url(#${id}lip)`, intake: "#1d2128", wing: `url(#${id}wing)`, wingTop: `url(#${id}wtop)`, wingUnder: `url(#${id}wund)`,
    highlight: "rgba(255,255,255,0.55)", tail: `url(#${id}tail)`, tailShade: "rgba(0,0,0,0.12)", glass: "#1f242b", line: "rgba(70,76,86,0.35)", prop: "rgba(55,61,70,0.42)", none: "none",
  })[f];
  const stroke = (s?: string) => (s === "outline" ? "#7f8792" : s === "door" ? "#a3aab4" : s === "tail" ? "rgba(0,0,0,0.28)" : "none");
  return (
    <svg viewBox={`${x} ${y} ${w} ${h}`} role="img" aria-label={label ?? p.name}
      style={{ display: "block", width: "100%", maxWidth: width, height: "auto", aspectRatio: `${w} / ${h}` }}>
      <defs>
        <linearGradient id={`${id}skin`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#e6e9ec" /><stop offset="0.14" stopColor="#ffffff" /><stop offset="0.5" stopColor="#f5f6f8" /><stop offset="0.76" stopColor="#dfe2e6" /><stop offset="1" stopColor="#adb3bb" />
        </linearGradient>
        <linearGradient id={`${id}core`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#9aa1aa" /><stop offset="0.45" stopColor="#6d747e" /><stop offset="1" stopColor="#3f454e" />
        </linearGradient>
        <linearGradient id={`${id}lip`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#ffffff" /><stop offset="0.6" stopColor="#e4e7eb" /><stop offset="1" stopColor="#b5bbc3" />
        </linearGradient>
        <linearGradient id={`${id}wtop`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#eef0f3" /><stop offset="1" stopColor="#c6cbd2" />
        </linearGradient>
        <linearGradient id={`${id}wund`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#8e959f" /><stop offset="1" stopColor="#5d646e" />
        </linearGradient>
        <linearGradient id={`${id}tail`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor={tail} /><stop offset="0.75" stopColor={tail} /><stop offset="1" stopColor={tail} stopOpacity="0.82" />
        </linearGradient>
        <linearGradient id={`${id}belly`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#e3e6ea" /><stop offset="1" stopColor="#b9bec6" />
        </linearGradient>
        <linearGradient id={`${id}eng`} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#f7f8fa" /><stop offset="0.35" stopColor="#e3e6ea" /><stop offset="0.75" stopColor="#c3c8cf" /><stop offset="1" stopColor="#8f96a0" />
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
