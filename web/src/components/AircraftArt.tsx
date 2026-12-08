// Original side-view aircraft drawings, one per body type, tail in the airline's colour.
// The iOS app draws the same shapes (Shared/AircraftArt.swift); keep the numbers in step.

export type BodyType = "narrow" | "wide" | "jumbo" | "a380" | "regional" | "turboprop";

/** Body type from a model name such as "Airbus A350-900" or "Boeing 737 MAX 8". */
export function bodyType(model?: string | null): BodyType {
  const m = (model ?? "").toUpperCase();
  if (/A380/.test(m)) return "a380";
  if (/747/.test(m)) return "jumbo";
  if (/A3[3-5]0|77[0-9]|78[0-9]|76[0-9]|A300|A310|MD-?11|DC-?10/.test(m)) return "wide";
  if (/ATR|DASH|Q[1-4]00|DHC|SAAB|SF340|FOKKER 50|TURBOPROP/.test(m)) return "turboprop";
  if (/CRJ|ERJ|EMB-?1[34]5|E?RJ ?1[34]5/.test(m)) return "regional";
  return "narrow";
}

interface Spec { h: number; end: number; engineW: number; engineH: number; engines: 1 | 2 }
const SPECS: Record<BodyType, Spec> = {
  narrow: { h: 26, end: 370, engineW: 46, engineH: 16, engines: 1 },
  wide: { h: 34, end: 372, engineW: 60, engineH: 22, engines: 1 },
  jumbo: { h: 34, end: 374, engineW: 46, engineH: 17, engines: 2 },
  a380: { h: 46, end: 374, engineW: 48, engineH: 18, engines: 2 },
  regional: { h: 22, end: 360, engineW: 46, engineH: 15, engines: 1 },
  turboprop: { h: 24, end: 350, engineW: 40, engineH: 12, engines: 1 },
};

export function AircraftArt({ model, tail = "#3a7bd5", width = 220, label }: { model?: string | null; tail?: string; width?: number; label?: string }) {
  const type = bodyType(model);
  const s = SPECS[type];
  const cy = 64, top = cy - s.h / 2, bot = cy + s.h / 2, e = s.end;
  const body = `M18 ${cy + 3} Q20 ${top} 58 ${top} L${e - 75} ${top} Q${e - 40} ${top} ${e + 4} ${top - 8} L${e + 8} ${top - 5} Q${e - 22} ${bot - 4} ${e - 78} ${bot} L58 ${bot} Q20 ${bot} 18 ${cy + 3} Z`;
  const tTail = type === "regional" || type === "turboprop";
  const fin = `M${e - 70} ${top + 1} L${e - 26} ${top - 44} L${e - 4} ${top - 44} L${e + 4} ${top - 6} Z`;
  const stab = tTail
    ? `M${e - 38} ${top - 44} L${e + 14} ${top - 49} L${e + 16} ${top - 45} L${e - 30} ${top - 40} Z`
    : `M${e - 44} ${cy - 2} L${e + 10} ${cy - 9} L${e + 13} ${cy - 5} L${e - 34} ${cy + 3} Z`;
  const wingY = type === "turboprop" ? top - 3 : bot - 4;
  const wing = type === "turboprop"
    ? `M136 ${top - 4} L252 ${top - 4} L254 ${top - 9} L138 ${top - 9} Z`
    : `M138 ${wingY} L262 ${wingY + 5} L266 ${wingY + 9} L138 ${wingY + 8} Z`;
  const engineX = type === "regional" ? e - 120 : type === "turboprop" ? 150 : 150;
  const engineY = type === "regional" ? top - 6 : type === "turboprop" ? top - 9 : bot + 1;
  const windows = (y: number, from: number, to: number) => <line x1={from} y1={y} x2={to} y2={y} stroke="#4b5563" strokeWidth={type === "a380" ? 3.2 : 2.8} strokeDasharray="3 4.2" strokeLinecap="round" />;
  return (
    <svg viewBox="0 0 400 130" width={width} height={(width * 130) / 400} role="img" aria-label={label ?? model ?? "Aircraft"} style={{ display: "block" }}>
      <path d={wing} fill="#c3c8d1" />
      <path d={fin} fill={tail} />
      <path d={body} fill="#f5f6f8" stroke="#c9ced6" strokeWidth="1.2" />
      {type === "jumbo" && <path d={`M44 ${top + 6} Q58 ${top - 14} 104 ${top - 14} L150 ${top - 8} L156 ${top + 1} L44 ${top + 6} Z`} fill="#f5f6f8" stroke="#c9ced6" strokeWidth="1.2" />}
      {type === "jumbo" && windows(top - 6, 74, 140)}
      <path d={`M${e - 70} ${top + 1} L${e - 26} ${top - 44} L${e - 4} ${top - 44} L${e + 4} ${top - 6} Q${e - 30} ${top + 4} ${e - 70} ${top + 1} Z`} fill={tail} />
      <path d={stab} fill={tTail ? tail : "#dfe2e8"} stroke={tTail ? "none" : "#c9ced6"} strokeWidth="1" />
      <path d={`M24 ${top + 10} Q30 ${top + 4} 44 ${top + 4} L46 ${top + 11} Z`} fill="#3b4250" />
      {type === "a380" ? <>{windows(top + 12, 64, e - 92)}{windows(top + 27, 60, e - 86)}</> : windows(top + 10, 64, type === "regional" ? e - 128 : e - 92)}
      {Array.from({ length: s.engines }).map((_, i) => (
        <g key={i} transform={`translate(${engineX + i * 62} ${engineY + i * 2}) scale(${i ? 0.92 : 1})`}>
          <rect x={0} y={0} width={s.engineW} height={s.engineH} rx={s.engineH / 2} fill="#d5d9e0" stroke="#b9bfc9" strokeWidth="1" />
          <rect x={2} y={2} width={7} height={s.engineH - 4} rx={3} fill="#5b6270" />
          {type === "turboprop" && <ellipse cx={-2} cy={s.engineH / 2} rx={2.4} ry={20} fill="#6b7280" opacity={0.55} />}
        </g>
      ))}
      <path d={`M58 ${bot - 3} L${e - 80} ${bot - 3}`} stroke={tail} strokeWidth="2.4" opacity="0.85" />
    </svg>
  );
}
