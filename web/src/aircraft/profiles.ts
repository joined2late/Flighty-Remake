// Side-view aircraft profiles drawn from published dimensions (length, fuselage diameter, overall height,
// engine size) so each model has its real proportions. Original drawings: plain white with the airline's
// colour on the fin. The same shapes are generated into Swift for the iPhone app (scripts/gen-aircraft.ts).
//
// Units: 1 metre = 10 units. x runs from the nose (0) to the tail; y points down, 0 is the fuselage centreline.

export type Fill = "skin" | "belly" | "engine" | "engineDark" | "engineCore" | "lip" | "intake" | "wing" | "wingTop" | "wingUnder" | "highlight" | "tail" | "tailShade" | "glass" | "line" | "prop" | "none";
export interface Shape { d: string; fill: Fill; stroke?: "outline" | "door" | "tail"; sw?: number }
export interface Profile { key: string; name: string; viewBox: [number, number, number, number]; shapes: Shape[] }

type Nose = "airbus" | "boeing737" | "boeing787" | "boeing777" | "a350" | "regional";
type Tip = "sharklet" | "scimitar" | "raked" | "a350" | "winglet" | "none";
type EngineKind = "turbofan" | "ultra" | "rear" | "turboprop";

interface Spec {
  name: string;
  L: number; // length, m
  D: number; // fuselage height, m
  H: number; // height to top of fin from ground, m
  clear: number; // ground to fuselage bottom, m
  nose: Nose;
  noseLen: number; // in fuselage diameters
  tailLen: number; // tail cone length, in diameters
  wingX: number; // wing root leading edge, fraction of length
  rootChord: number; // m
  engines: 2 | 4;
  engine: EngineKind;
  engineD: number; // nacelle diameter, m
  engineLen: number; // nacelle length, m
  tip: Tip;
  tTail?: boolean;
  highWing?: boolean;
  doors: number[]; // main-deck door positions, fraction of length
  upperDeck?: { to: number; rise: number }; // 747 hump: fraction of length, rise in m
  doubleDeck?: boolean; // A380
  finRoot: number; // fin root chord, m
  finSweep: number; // fin leading-edge sweep, degrees
  chevrons?: boolean;
}

const SPECS: Record<string, Spec> = {
  a319: { name: "Airbus A319", L: 33.84, D: 4.14, H: 11.76, clear: 1.9, nose: "airbus", noseLen: 1.55, tailLen: 2.6, wingX: 0.37, rootChord: 6.1, engines: 2, engine: "turbofan", engineD: 2.0, engineLen: 4.4, tip: "sharklet", doors: [0.11, 0.86], finRoot: 6.2, finSweep: 40 },
  a320: { name: "Airbus A320", L: 37.57, D: 4.14, H: 11.76, clear: 1.9, nose: "airbus", noseLen: 1.55, tailLen: 2.6, wingX: 0.37, rootChord: 6.1, engines: 2, engine: "turbofan", engineD: 2.2, engineLen: 4.9, tip: "sharklet", doors: [0.1, 0.42, 0.88], finRoot: 6.2, finSweep: 40 },
  a321: { name: "Airbus A321", L: 44.51, D: 4.14, H: 11.76, clear: 1.9, nose: "airbus", noseLen: 1.55, tailLen: 2.6, wingX: 0.38, rootChord: 6.3, engines: 2, engine: "turbofan", engineD: 2.2, engineLen: 4.9, tip: "sharklet", doors: [0.08, 0.33, 0.62, 0.9], finRoot: 6.2, finSweep: 40 },
  a220: { name: "Airbus A220", L: 38.7, D: 3.7, H: 11.5, clear: 1.6, nose: "airbus", noseLen: 1.7, tailLen: 2.8, wingX: 0.4, rootChord: 5.5, engines: 2, engine: "turbofan", engineD: 2.1, engineLen: 4.7, tip: "winglet", doors: [0.1, 0.87], finRoot: 6.0, finSweep: 40 },
  b737: { name: "Boeing 737-800", L: 39.47, D: 4.01, H: 12.5, clear: 1.2, nose: "boeing737", noseLen: 1.75, tailLen: 2.5, wingX: 0.39, rootChord: 7.3, engines: 2, engine: "turbofan", engineD: 1.95, engineLen: 4.2, tip: "winglet", doors: [0.09, 0.4, 0.88], finRoot: 7.0, finSweep: 35 },
  b737max: { name: "Boeing 737 MAX", L: 39.52, D: 4.01, H: 12.3, clear: 1.2, nose: "boeing737", noseLen: 1.75, tailLen: 2.6, wingX: 0.39, rootChord: 7.3, engines: 2, engine: "turbofan", engineD: 2.2, engineLen: 4.6, tip: "scimitar", doors: [0.09, 0.4, 0.88], finRoot: 7.0, finSweep: 35 },
  b757: { name: "Boeing 757", L: 47.32, D: 4.01, H: 13.6, clear: 1.8, nose: "boeing737", noseLen: 1.8, tailLen: 2.6, wingX: 0.38, rootChord: 7.7, engines: 2, engine: "turbofan", engineD: 2.3, engineLen: 5.3, tip: "winglet", doors: [0.08, 0.28, 0.62, 0.9], finRoot: 7.5, finSweep: 38 },
  b767: { name: "Boeing 767", L: 54.94, D: 5.41, H: 15.85, clear: 2.0, nose: "boeing777", noseLen: 1.6, tailLen: 2.5, wingX: 0.38, rootChord: 9.5, engines: 2, engine: "turbofan", engineD: 2.9, engineLen: 6.0, tip: "winglet", doors: [0.08, 0.38, 0.9], finRoot: 9.0, finSweep: 40 },
  b787: { name: "Boeing 787-9", L: 62.81, D: 5.94, H: 17.02, clear: 2.4, nose: "boeing787", noseLen: 1.65, tailLen: 2.6, wingX: 0.4, rootChord: 10.5, engines: 2, engine: "ultra", engineD: 3.3, engineLen: 7.0, tip: "raked", doors: [0.07, 0.29, 0.6, 0.9], finRoot: 10, finSweep: 40, chevrons: true },
  b777: { name: "Boeing 777-300ER", L: 73.86, D: 6.2, H: 18.5, clear: 2.4, nose: "boeing777", noseLen: 1.55, tailLen: 2.4, wingX: 0.38, rootChord: 12.0, engines: 2, engine: "ultra", engineD: 3.9, engineLen: 7.3, tip: "raked", doors: [0.07, 0.24, 0.48, 0.72, 0.91], finRoot: 11, finSweep: 40 },
  a330: { name: "Airbus A330-300", L: 63.66, D: 5.64, H: 16.83, clear: 2.3, nose: "airbus", noseLen: 1.5, tailLen: 2.6, wingX: 0.38, rootChord: 10.6, engines: 2, engine: "ultra", engineD: 3.1, engineLen: 6.6, tip: "winglet", doors: [0.07, 0.28, 0.67, 0.9], finRoot: 9.5, finSweep: 42 },
  a350: { name: "Airbus A350-900", L: 66.8, D: 6.09, H: 17.05, clear: 2.5, nose: "a350", noseLen: 1.65, tailLen: 2.6, wingX: 0.39, rootChord: 11.5, engines: 2, engine: "ultra", engineD: 3.4, engineLen: 7.4, tip: "a350", doors: [0.07, 0.27, 0.62, 0.9], finRoot: 10, finSweep: 40 },
  b747: { name: "Boeing 747-400", L: 70.66, D: 6.5, H: 19.4, clear: 2.2, nose: "boeing777", noseLen: 1.55, tailLen: 2.5, wingX: 0.37, rootChord: 14.0, engines: 4, engine: "turbofan", engineD: 2.9, engineLen: 6.0, tip: "winglet", upperDeck: { to: 0.37, rise: 2.3 }, doors: [0.06, 0.21, 0.42, 0.62, 0.86], finRoot: 12, finSweep: 45 },
  a380: { name: "Airbus A380", L: 72.72, D: 8.4, H: 24.1, clear: 2.4, nose: "airbus", noseLen: 1.15, tailLen: 2.2, wingX: 0.36, rootChord: 17.0, engines: 4, engine: "ultra", engineD: 3.4, engineLen: 7.0, tip: "winglet", doubleDeck: true, doors: [0.07, 0.25, 0.48, 0.72, 0.9], finRoot: 14, finSweep: 40 },
  e190: { name: "Embraer E190", L: 36.24, D: 3.35, H: 10.57, clear: 1.4, nose: "regional", noseLen: 1.8, tailLen: 2.9, wingX: 0.41, rootChord: 5.0, engines: 2, engine: "turbofan", engineD: 1.8, engineLen: 4.1, tip: "winglet", doors: [0.1, 0.88], finRoot: 5.6, finSweep: 40 },
  crj900: { name: "Bombardier CRJ900", L: 36.4, D: 2.69, H: 7.5, clear: 1.3, nose: "regional", noseLen: 2.1, tailLen: 3.4, wingX: 0.43, rootChord: 4.6, engines: 2, engine: "rear", engineD: 1.5, engineLen: 4.4, tip: "winglet", tTail: true, doors: [0.11, 0.84], finRoot: 5.0, finSweep: 40 },
  atr72: { name: "ATR 72", L: 27.17, D: 2.9, H: 7.65, clear: 1.0, nose: "regional", noseLen: 1.75, tailLen: 3.2, wingX: 0.38, rootChord: 2.6, engines: 2, engine: "turboprop", engineD: 1.25, engineLen: 4.6, tip: "none", tTail: true, highWing: true, doors: [0.1, 0.82], finRoot: 4.2, finSweep: 30 },
  q400: { name: "De Havilland Dash 8-400", L: 32.83, D: 2.7, H: 8.34, clear: 1.2, nose: "regional", noseLen: 1.8, tailLen: 3.0, wingX: 0.37, rootChord: 2.9, engines: 2, engine: "turboprop", engineD: 1.3, engineLen: 6.4, tip: "none", tTail: true, highWing: true, doors: [0.1, 0.86], finRoot: 4.8, finSweep: 33 },
};

/** Model-name patterns (checked in order against the upper-cased name) and the profile each maps to. */
export const KEY_RULES: [string, string][] = [
  ["A380", "a380"], ["747", "b747"], ["A35[0K]", "a350"], ["A33[0-9]|A340|A300|A310", "a330"],
  ["777|77W|77L", "b777"], ["787|78[89X]", "b787"], ["767|76[34W]", "b767"], ["757|75[23W]", "b757"],
  ["737.?MAX|7M[89]|B3[89]M|MAX ?[89]", "b737max"], ["737|73[789H]", "b737"],
  ["A321|32[1Q]", "a321"], ["A319|319", "a319"], ["A320|32[0N]", "a320"], ["A220|BCS|CS[13]00", "a220"],
  ["E1[79][0-9]|E-?JET|EMBRAER 1[79]|E19|E17|E29|E75|E90|E95", "e190"], ["CRJ|CR[79K]|ERJ|E145", "crj900"],
  ["ATR|AT[47]", "atr72"], ["DASH|Q400|DH8|DHC", "q400"],
];

/** Profile key for a model name such as "Airbus A350-900" or "Boeing 737 MAX 8". */
export function profileKey(model?: string | null): string {
  const m = (model ?? "").toUpperCase().replace(/\s+/g, " ");
  for (const [re, k] of KEY_RULES) if (new RegExp(re).test(m)) return k;
  return "a320";
}

// ---------- path helpers ----------
const f = (n: number) => (Math.round(n * 10) / 10).toString();
const P = (x: number, y: number) => `${f(x)} ${f(y)}`;
const rrect = (x: number, y: number, w: number, h: number, r: number) => {
  r = Math.min(r, w / 2, h / 2);
  return `M${P(x + r, y)}L${P(x + w - r, y)}Q${P(x + w, y)} ${P(x + w, y + r)}L${P(x + w, y + h - r)}Q${P(x + w, y + h)} ${P(x + w - r, y + h)}L${P(x + r, y + h)}Q${P(x, y + h)} ${P(x, y + h - r)}L${P(x, y + r)}Q${P(x, y)} ${P(x + r, y)}Z`;
};
const ellipse = (cx: number, cy: number, rx: number, ry: number) => {
  const k = 0.5523;
  return `M${P(cx - rx, cy)}C${P(cx - rx, cy - ry * k)} ${P(cx - rx * k, cy - ry)} ${P(cx, cy - ry)}C${P(cx + rx * k, cy - ry)} ${P(cx + rx, cy - ry * k)} ${P(cx + rx, cy)}C${P(cx + rx, cy + ry * k)} ${P(cx + rx * k, cy + ry)} ${P(cx, cy + ry)}C${P(cx - rx * k, cy + ry)} ${P(cx - rx, cy + ry * k)} ${P(cx - rx, cy)}Z`;
};
const poly = (pts: [number, number][]) => "M" + pts.map(([x, y]) => P(x, y)).join("L") + "Z";

export function buildProfile(key: string): Profile {
  const s = SPECS[key] ?? SPECS.a320;
  const u = 10; // units per metre
  const L = s.L * u, D = s.D * u, r = D / 2;
  const n = s.noseLen * D, t = s.tailLen * D;
  const shapes: Shape[] = [];
  const add = (d: string, fill: Fill, stroke?: Shape["stroke"], sw?: number) => shapes.push({ d, fill, stroke, sw });

  // Fin height above the fuselage top, from overall height.
  const finH = Math.max(1.6 * u, (s.H - s.clear - s.D) * u);
  const wingRootX = s.wingX * L;
  const chord = s.rootChord * u;
  const top = -r, bot = r;

  // ----- far-side parts (drawn first) -----
  // Far engine(s) of a four-engined aircraft sit behind and slightly higher.
  const engineAt = (cx: number, cy: number, k: number, dark = false) => {
    const eL = s.engineLen * u * k, eD = s.engineD * u * k, x0 = cx - eL / 2, rr = eD / 2;
    if (s.engine === "turboprop") {
      // Nacelle hanging under a high wing with a spinner and a blurred propeller disc.
      add(`M${P(x0, cy - rr * 0.2)}C${P(x0 + eL * 0.1, cy - rr)} ${P(x0 + eL * 0.4, cy - rr)} ${P(x0 + eL * 0.7, cy - rr * 0.9)}L${P(x0 + eL, cy - rr * 0.5)}L${P(x0 + eL, cy + rr * 0.3)}C${P(x0 + eL * 0.6, cy + rr * 1.1)} ${P(x0 + eL * 0.2, cy + rr * 1.1)} ${P(x0, cy + rr * 0.4)}Z`, dark ? "engineDark" : "engine", "outline", 0.6);
      add(`M${P(x0, cy - rr * 0.3)}Q${P(x0 - rr * 0.9, cy + rr * 0.05)} ${P(x0, cy + rr * 0.45)}Z`, "engineDark");
      add(ellipse(x0 - rr * 0.2, cy + rr * 0.07, rr * 0.22, 2.0 * u), "prop");
      return;
    }
    // Turbofan seen a little from the front: cowl, exhaust sleeve and plug, then the intake lip and fan face.
    const fanLen = eL * (s.engine === "ultra" ? 0.76 : 0.68);
    const cx0 = x0 + fanLen, coreLen = eL - fanLen;
    // exhaust sleeve and plug (behind the cowl)
    add(`M${P(cx0 - 2, cy - rr * 0.62)}C${P(cx0 + coreLen * 0.4, cy - rr * 0.56)} ${P(cx0 + coreLen * 0.75, cy - rr * 0.42)} ${P(cx0 + coreLen * 0.85, cy - rr * 0.3)}L${P(cx0 + coreLen * 0.85, cy + rr * 0.3)}C${P(cx0 + coreLen * 0.75, cy + rr * 0.42)} ${P(cx0 + coreLen * 0.4, cy + rr * 0.56)} ${P(cx0 - 2, cy + rr * 0.62)}Z`, "engineCore", "outline", 0.5);
    add(`M${P(cx0 + coreLen * 0.84, cy - rr * 0.24)}Q${P(cx0 + coreLen * 1.12, cy - rr * 0.02)} ${P(cx0 + coreLen * 1.18, cy)}Q${P(cx0 + coreLen * 1.12, cy + rr * 0.02)} ${P(cx0 + coreLen * 0.84, cy + rr * 0.24)}Z`, "engineDark");
    // cowl
    add(`M${P(x0 + rr * 0.12, cy - rr)}C${P(x0 + fanLen * 0.35, cy - rr * 1.04)} ${P(x0 + fanLen * 0.8, cy - rr * 0.98)} ${P(x0 + fanLen, cy - rr * 0.74)}L${P(x0 + fanLen, cy + rr * 0.74)}C${P(x0 + fanLen * 0.8, cy + rr * 0.98)} ${P(x0 + fanLen * 0.35, cy + rr * 1.04)} ${P(x0 + rr * 0.12, cy + rr)}Z`, dark ? "engineDark" : "engine", "outline", 0.6);
    // cowl highlight band
    add(`M${P(x0 + rr * 0.3, cy - rr * 0.62)}C${P(x0 + fanLen * 0.5, cy - rr * 0.7)} ${P(x0 + fanLen * 0.8, cy - rr * 0.6)} ${P(x0 + fanLen * 0.96, cy - rr * 0.45)}L${P(x0 + fanLen * 0.96, cy - rr * 0.3)}C${P(x0 + fanLen * 0.7, cy - rr * 0.42)} ${P(x0 + fanLen * 0.4, cy - rr * 0.46)} ${P(x0 + rr * 0.3, cy - rr * 0.38)}Z`, "highlight");
    // intake lip (a narrow ellipse: the face is turned slightly towards us) and the dark fan inside it
    add(ellipse(x0 + rr * 0.12, cy, rr * 0.3, rr), "lip", "outline", 0.5);
    add(ellipse(x0 + rr * 0.15, cy + rr * 0.02, rr * 0.2, rr * 0.8), "intake");
    add(ellipse(x0 + rr * 0.14, cy + rr * 0.02, rr * 0.06, rr * 0.18), "engineDark");
    if (s.chevrons) {
      const pts: [number, number][] = [];
      const zig = 6;
      for (let i = 0; i <= zig; i++) pts.push([x0 + fanLen + (i % 2 ? rr * 0.12 : 0), cy - rr * 0.78 + (i / zig) * rr * 1.56]);
      add("M" + pts.map(([x, y]) => P(x, y)).join("L"), "none", "outline", 0.7);
    }
  };


  // Far wing tip device peeking above the fuselage line is left out for clarity.

  // ----- fuselage -----
  const ny = r * 0.12;
  let nose: string;
  switch (s.nose) {
    case "boeing737":
      nose = `M${P(0, ny)}C${P(n * 0.06, -r * 0.42)} ${P(n * 0.38, -r * 0.86)} ${P(n * 0.62, -r * 0.95)}C${P(n * 0.8, -r)} ${P(n, -r)} ${P(n, -r)}`;
      break;
    case "boeing787":
      nose = `M${P(0, ny)}C${P(n * 0.02, -r * 0.5)} ${P(n * 0.35, -r * 0.97)} ${P(n * 0.75, -r * 0.99)}L${P(n, -r)}`;
      break;
    case "a350":
      nose = `M${P(0, ny)}C${P(n * 0.01, -r * 0.55)} ${P(n * 0.32, -r * 0.98)} ${P(n * 0.7, -r)}L${P(n, -r)}`;
      break;
    case "regional":
      nose = `M${P(0, ny)}C${P(n * 0.08, -r * 0.4)} ${P(n * 0.42, -r * 0.92)} ${P(n * 0.7, -r * 0.98)}L${P(n, -r)}`;
      break;
    default: // airbus, boeing777: rounder
      nose = `M${P(0, ny)}C${P(0, -r * 0.6)} ${P(n * 0.28, -r)} ${P(n * 0.68, -r)}L${P(n, -r)}`;
  }
  const tailStart = L - t;
  const tipY = -r * 0.38;
  const body =
    nose +
    `L${P(tailStart, -r)}` +
    `C${P(tailStart + t * 0.55, -r)} ${P(L - t * 0.08, -r * 0.78)} ${P(L, tipY)}` +
    `L${P(L, tipY + r * 0.22)}` +
    `C${P(L - t * 0.3, -r * 0.05)} ${P(L - t * 0.8, r * 0.98)} ${P(tailStart - t * 0.2, r)}` +
    `L${P(n * 0.85, r)}` +
    `C${P(n * 0.35, r)} ${P(0, r * 0.7)} ${P(0, ny)}Z`;
  add(body, "skin", "outline", 0.8);

  // 747 upper deck
  if (s.upperDeck) {
    const ux = s.upperDeck.to * L, rise = s.upperDeck.rise * u;
    add(`M${P(n * 0.35, -r * 0.92)}C${P(n * 0.6, -r - rise * 1.05)} ${P(n * 1.1, -r - rise)} ${P(n * 1.6, -r - rise)}L${P(ux - rise * 2.2, -r - rise)}C${P(ux - rise * 0.8, -r - rise)} ${P(ux - rise * 0.6, -r - rise * 0.1)} ${P(ux + rise * 0.6, -r + 1)}L${P(n * 0.35, -r + 1)}Z`, "skin", "outline", 0.8);
  }

  // Belly fairing where the wing meets the body
  if (!s.highWing) {
    const fx0 = wingRootX - chord * 0.25, fx1 = wingRootX + chord * 1.25;
    add(`M${P(fx0, r * 0.82)}C${P(fx0 + chord * 0.3, r * 1.1)} ${P(fx1 - chord * 0.4, r * 1.12)} ${P(fx1, r * 0.86)}Z`, "belly", "outline", 0.5);
  } else {
    // landing-gear sponson under a high-wing turboprop
    const gx = wingRootX + chord * 0.2;
    add(`M${P(gx, r * 0.75)}C${P(gx + 0.6 * u, r * 1.22)} ${P(gx + 3.4 * u, r * 1.22)} ${P(gx + 4.2 * u, r * 0.75)}Z`, "belly", "outline", 0.5);
  }

  // ----- wing (near side) -----
  if (s.highWing) {
    // High wing sitting on the fuselage, with its root fairing.
    const x0 = wingRootX - chord * 0.3, wc = chord * 1.6;
    add(`M${P(x0 - chord * 0.6, top + 2)}C${P(x0 - chord * 0.2, top - r * 0.12)} ${P(x0, top - r * 0.42)} ${P(x0 + wc * 0.3, top - r * 0.46)}C${P(x0 + wc * 0.6, top - r * 0.46)} ${P(x0 + wc, top - r * 0.3)} ${P(x0 + wc + chord * 0.9, top + 2)}Z`, "skin", "outline", 0.7);
    add(poly([[x0 + wc * 0.05, top - r * 0.2], [x0 + wc * 0.95, top - r * 0.14], [x0 + wc * 0.95, top - r * 0.05], [x0 + wc * 0.05, top - r * 0.1]]), "wing");
  }


  // Cockpit windows
  const cw = (x0: number, x1: number, yTop: number, yBot: number, slope: number) =>
    add(poly([[x0, yBot], [x0 + slope, yTop], [x1, yTop + (yBot - yTop) * 0.05], [x1 + slope * 0.1, yBot]]), "glass");
  if (s.nose === "a350") {
    // dark "mask" around the windscreen
    add(`M${P(n * 0.18, -r * 0.42)}C${P(n * 0.3, -r * 0.7)} ${P(n * 0.5, -r * 0.74)} ${P(n * 0.86, -r * 0.62)}L${P(n * 0.86, -r * 0.4)}C${P(n * 0.6, -r * 0.34)} ${P(n * 0.35, -r * 0.32)} ${P(n * 0.18, -r * 0.42)}Z`, "glass");
  } else {
    const yT = s.nose === "boeing737" ? -r * 0.66 : -r * 0.62;
    cw(n * 0.34, n * 0.5, yT, -r * 0.46, n * 0.05);
    cw(n * 0.53, n * 0.68, yT + r * 0.01, -r * 0.46, n * 0.015);
    cw(n * 0.71, n * 0.8, yT + r * 0.03, -r * 0.47, 0);
  }

  // Cabin windows (21-inch pitch), skipping the doors.
  const pitch = 0.533 * u;
  const wH = Math.min(0.42 * u, D * 0.1), wW = wH * 0.68;
  const rows = s.doubleDeck ? [-r * 0.47, r * 0.02] : [-r * 0.28];
  const doorW = (s.D > 5 ? 1.07 : 0.81) * u, doorH = Math.min(1.93 * u, D * 0.48);
  const doorXs = s.doors.map((d) => d * L);
  let winPath = "";
  for (const wy of rows) {
    for (let x = n + pitch * 0.6; x < tailStart - pitch * 0.4; x += pitch) {
      if (doorXs.some((dx) => Math.abs(x - dx) < doorW * 0.9)) continue;
      if (!s.highWing && !s.doubleDeck && x > wingRootX + chord * 0.05 && x < wingRootX + chord * 0.4 && s.doors.length > 3) continue; // overwing exits gap
      winPath += rrect(x - wW / 2, wy - wH / 2, wW, wH, wW * 0.45);
    }
  }
  if (s.upperDeck) {
    const wy = -r - s.upperDeck.rise * u * 0.52;
    for (let x = n * 1.35; x < s.upperDeck.to * L - s.upperDeck.rise * u * 2.4; x += pitch) winPath += rrect(x - wW / 2, wy - wH / 2, wW, wH, wW * 0.45);
  }
  if (winPath) add(winPath, "glass");

  // Doors (outlines)
  let doorPath = "";
  for (const dx of doorXs) {
    for (const wy of rows) doorPath += rrect(dx - doorW / 2, wy - doorH * 0.42, doorW, doorH, doorW * 0.18);
  }
  add(doorPath, "none", "door", 0.7);

  // ----- tail -----
  const finLE = tailStart + t * 0.1 - s.finRoot * u * 0.35;
  const finRoot = s.finRoot * u;
  const sweep = Math.tan((s.finSweep * Math.PI) / 180);
  const finTop = -r - finH;
  const tipLE = finLE + finH * sweep;
  const tipChord = finRoot * (s.tTail ? 0.62 : 0.38);
  const finTE = Math.min(L - t * 0.02, tipLE + tipChord + finH * 0.12);
  const fin = `M${P(finLE - finRoot * 0.35, -r + 0.6)}C${P(finLE - finRoot * 0.1, -r)} ${P(finLE, -r - finH * 0.08)} ${P(finLE + finH * 0.08 * sweep, -r - finH * 0.12)}L${P(tipLE, finTop)}L${P(tipLE + tipChord, finTop)}L${P(finTE, -r * 0.55)}C${P(finTE - t * 0.1, -r * 0.85)} ${P(finLE, -r * 0.98)} ${P(finLE - finRoot * 0.35, -r + 0.6)}Z`;
  add(fin, "tail", "tail", 0.6);
  // shading on the fin's trailing half (rudder)
  add(poly([[tipLE + tipChord * 0.62, finTop], [tipLE + tipChord, finTop], [finTE, -r * 0.55], [finTE - (finTE - finLE) * 0.18, -r * 0.82]]), "tailShade");

  // Horizontal tailplane
  if (s.tTail) {
    const hx = tipLE - finRoot * 0.15;
    add(poly([[hx, finTop + 0.25 * u], [hx + finRoot * 0.9, finTop - 0.35 * u], [hx + finRoot * 1.15, finTop - 0.15 * u], [hx + finRoot * 0.95, finTop + 0.45 * u]]), "tail", "tail", 0.5);
  } else {
    // Swept tailplane on the tail cone, its upper surface just visible above a darker underside.
    const hx = tailStart + t * 0.12;
    const tipX = L - t * 0.04, tipY = -r * 0.34;
    add(poly([[hx, r * 0.04], [tipX - t * 0.2, tipY], [tipX, tipY + r * 0.04], [hx + t * 0.62, r * 0.2]]), "wingUnder", "outline", 0.5);
    add(poly([[hx, r * 0.04], [tipX - t * 0.2, tipY], [tipX - t * 0.03, tipY + r * 0.02], [hx + t * 0.4, r * 0.0]]), "wingTop");
  }

  // Seams: radome joint behind the nose, rudder hinge line.
  add(`M${P(n * 0.3, -r * 0.94)}C${P(n * 0.26, -r * 0.3)} ${P(n * 0.26, r * 0.3)} ${P(n * 0.3, r * 0.95)}`, "none", "door", 0.4);
  add(`M${P(tipLE + tipChord * 0.58, finTop)}L${P(finTE - (finTE - finLE) * 0.2, -r * 0.82)}`, "none", "tail", 0.5);
  // Antennas on the crown.
  for (const ax of [0.24, 0.46, 0.58]) add(poly([[ax * L, -r + 0.5], [ax * L + 0.18 * u, -r - 0.3 * u], [ax * L + 0.3 * u, -r - 0.3 * u], [ax * L + 0.42 * u, -r + 0.5]]), "line");

  // ----- near wing (low-wing jets): in front of the body, root below the centreline, rising to the tip -----
  if (!s.highWing) {
    const lx0 = wingRootX - chord * 0.3, ly0 = r * 0.42; // leading edge at the root fairing
    const span = chord * (s.engines === 4 ? 1.75 : 1.6);
    const tx = lx0 + span, ty = -r * 0.74; // leading edge at the tip
    const tipC = chord * (s.tip === "raked" ? 0.4 : 0.36);
    const kx = wingRootX + chord * 1.12, ky = r * 0.12; // trailing-edge kink
    const rx = wingRootX + chord * 0.9, ry = r * 0.66; // trailing edge at the root
    const teTipX = tx + tipC + (s.tip === "raked" ? chord * 0.2 : 0), teTipY = ty + r * 0.06;
    // underside visible behind the trailing edge (flaps), then the upper surface
    add(poly([[rx, ry], [kx, ky], [teTipX, teTipY], [teTipX - chord * 0.04, teTipY + r * 0.07], [kx - chord * 0.02, ky + r * 0.16], [rx - chord * 0.06, ry + r * 0.14]]), "wingUnder", "outline", 0.5);
    add(poly([[lx0, ly0], [tx, ty], [teTipX, teTipY], [kx, ky], [rx, ry], [lx0 + chord * 0.2, ly0 + r * 0.22]]), "wingTop", "outline", 0.6);
    // leading-edge slat line and a soft sheen
    add(`M${P(lx0 + chord * 0.08, ly0 + r * 0.02)}L${P(tx + tipC * 0.12, ty + r * 0.05)}`, "none", "door", 0.5);
    add(poly([[lx0 + chord * 0.25, ly0 + r * 0.02], [tx + tipC * 0.25, ty + r * 0.06], [tx + tipC * 0.6, ty + r * 0.07], [lx0 + chord * 0.55, ly0 + r * 0.03]]), "highlight");
    // flap-track fairings hanging below the trailing edge
    for (const k of [0.22, 0.48, 0.7]) {
      const fx = kx + (teTipX - kx) * k, fy = ky + (teTipY - ky) * k;
      add(`M${P(fx - chord * 0.1, fy + r * 0.04)}C${P(fx - chord * 0.04, fy + r * 0.1)} ${P(fx + chord * 0.06, fy + r * 0.1)} ${P(fx + chord * 0.1, fy + r * 0.05)}Z`, "wingUnder");
    }
    // wingtip device
    const wh = { sharklet: 2.4, scimitar: 2.9, winglet: 2.1, a350: 2.6, raked: 0, none: 0 }[s.tip] * u * (s.D / 4);
    if (wh > 0) {
      const bx = tx + tipC * 0.15, by = ty + r * 0.02;
      if (s.tip === "sharklet" || s.tip === "a350") {
        add(`M${P(bx, by)}Q${P(bx + tipC * 0.55, by - wh * 0.15)} ${P(bx + tipC * 0.95, by - wh)}L${P(bx + tipC * 1.3, by - wh)}Q${P(bx + tipC * 1.05, by - wh * 0.3)} ${P(teTipX, teTipY)}Z`, "wingTop", "outline", 0.6);
      } else if (s.tip === "scimitar") {
        add(poly([[bx, by], [bx + tipC * 0.75, by - wh], [bx + tipC * 1.15, by - wh], [teTipX, teTipY]]), "wingTop", "outline", 0.6);
        add(poly([[bx + tipC * 0.3, by + 2], [bx + tipC * 0.75, by + wh * 0.4], [bx + tipC * 1.0, by + wh * 0.4], [teTipX, teTipY]]), "wingUnder", "outline", 0.6);
      } else {
        add(poly([[bx, by], [bx + tipC * 0.7, by - wh], [bx + tipC * 1.1, by - wh], [teTipX, teTipY]]), "wingTop", "outline", 0.6);
      }
    }
  }

  // ----- near engines -----
  if (s.engine === "rear") {
    engineAt(L - t - s.engineLen * u * 0.15, -r * 0.55, 1);
    // pylon
    add(poly([[L - t - s.engineLen * u * 0.3, -r * 0.2], [L - t + s.engineLen * u * 0.1, -r * 0.2], [L - t + s.engineLen * u * 0.05, r * 0.15], [L - t - s.engineLen * u * 0.2, r * 0.15]]), "engine", "outline", 0.5);
  } else if (s.engine === "turboprop") {
    engineAt(wingRootX - chord * 0.3 + s.engineLen * u * 0.2, top + r * 0.12, 1);
  } else {
    // Engines hang forward of the wing on pylons; the outer pair of a four-engined jet sits further out
    // along the rising wing, so it appears further back and higher.
    const k = 1.12;
    const place = (cx: number, cy: number) => {
      const eL = s.engineLen * u * k, eD = s.engineD * u * k;
      add(poly([[cx - eL * 0.1, cy - eD * 0.42], [cx + eL * 0.5, cy - eD * 0.9], [cx + eL * 0.62, cy - eD * 0.75], [cx + eL * 0.35, cy - eD * 0.36]]), "wingUnder", "outline", 0.5);
      engineAt(cx, cy, k);
    };
    const cx = wingRootX - chord * 0.02;
    if (s.engines === 4) place(cx + chord * 0.62, r * 0.5);
    place(cx, r * 0.98);
  }

  // Bounds: nose to tail, fin top to engine/gear bottom.
  const minY = Math.min(finTop, s.upperDeck ? -r - s.upperDeck.rise * u : -r) - 0.8 * u;
  const maxY = (s.engine === "turbofan" || s.engine === "ultra" ? Math.max(r * 0.98 + s.engineD * u * 0.62, r * 1.3) : Math.max(bot + s.engineD * u * 0.95, r * 1.2)) + 0.5 * u;
  const pad = 0.8 * u;
  return { key, name: s.name, viewBox: [-pad, minY, L + pad * 2 + t * 0.08, maxY - minY], shapes };
}

export const PROFILE_KEYS = Object.keys(SPECS);
