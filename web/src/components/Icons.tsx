type P = { size?: number; color?: string; style?: React.CSSProperties };

const svg = (size: number, children: React.ReactNode, style?: React.CSSProperties, vb = 24) => (
  <svg width={size} height={size} viewBox={`0 0 ${vb} ${vb}`} fill="none" style={style} aria-hidden>
    {children}
  </svg>
);

/** Plane pointing up (north); rotate with CSS for heading. */
export const Plane = ({ size = 18, color = "currentColor", style }: P) =>
  svg(size, <path fill={color} d="M12 1.6c.9 0 1.5 1.3 1.5 3.1v5l7.8 4.6c.4.2.6.6.6 1v1.2c0 .4-.4.6-.8.5l-7.6-2.4v4.6l2.3 1.7c.2.2.3.4.3.6v1c0 .3-.3.5-.6.4L12 21.8l-3.5 1.1c-.3.1-.6-.1-.6-.4v-1c0-.2.1-.5.3-.6l2.3-1.7v-4.6l-7.6 2.4c-.4.1-.8-.1-.8-.5v-1.2c0-.4.2-.8.6-1l7.8-4.6v-5C10.5 2.9 11.1 1.6 12 1.6Z" />, style);

export const People = ({ size = 22, color = "currentColor" }: P) =>
  svg(size, <g fill={color}><circle cx="8.5" cy="8" r="3.5" /><circle cx="16.5" cy="8.5" r="3" /><path d="M1.5 19c0-3.6 3.1-6 7-6s7 2.4 7 6c0 .6-.4 1-1 1h-12c-.6 0-1-.4-1-1Z" /><path d="M15.6 13.2c3.6-.4 6.9 1.6 6.9 5 0 .5-.4.8-.9.8h-4.4c.2-2.4-.4-4.3-1.6-5.8Z" /></g>);

export const Clock = ({ size = 22, color = "currentColor" }: P) =>
  svg(size, <g stroke={color} strokeWidth="2.2" strokeLinecap="round"><circle cx="12" cy="12" r="9" /><path d="M12 7v5l3 2" /></g>);

export const Search = ({ size = 22, color = "currentColor" }: P) =>
  svg(size, <g stroke={color} strokeWidth="2.4" strokeLinecap="round"><circle cx="10.5" cy="10.5" r="6.5" /><path d="m15.5 15.5 5 5" /></g>);

export const Close = ({ size = 12, color = "#C7C7CC" }: P) =>
  svg(size, <path d="M2 2l20 20M22 2 2 22" stroke={color} strokeWidth="3.4" strokeLinecap="round" />);

export const Chevron = ({ size = 14, color = "currentColor" }: P) =>
  svg(size, <path d="m8 3 9 9-9 9" stroke={color} strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" />);

export const Plus = ({ size = 18, color = "currentColor" }: P) =>
  svg(size, <path d="M12 3v18M3 12h18" stroke={color} strokeWidth="2.6" strokeLinecap="round" />);

export const Gear = ({ size = 20, color = "currentColor" }: P) =>
  svg(size, <g stroke={color} strokeWidth="2"><circle cx="12" cy="12" r="3.2" /><path strokeLinecap="round" d="M12 2.5v2.2M12 19.3v2.2M21.5 12h-2.2M4.7 12H2.5M18.7 5.3l-1.6 1.6M6.9 17.1l-1.6 1.6M18.7 18.7l-1.6-1.6M6.9 6.9 5.3 5.3" /><circle cx="12" cy="12" r="6.8" /></g>);

export const Share = ({ size = 20, color = "currentColor" }: P) =>
  svg(size, <g stroke={color} strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M12 15V3M7.5 7.5 12 3l4.5 4.5" /><path d="M8 10H6a2 2 0 0 0-2 2v7a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-7a2 2 0 0 0-2-2h-2" /></g>);

export const Locate = ({ size = 20, color = "currentColor" }: P) =>
  svg(size, <path d="M21 3 3 10.5l7.5 3 3 7.5L21 3Z" stroke={color} strokeWidth="2" strokeLinejoin="round" />);

export const MapPin = ({ size = 13, color = "currentColor" }: P) =>
  svg(size, <path fill={color} d="M12 1.8a7.6 7.6 0 0 0-7.6 7.6c0 5.4 6.5 12 6.8 12.3.4.4 1.2.4 1.6 0 .3-.3 6.8-6.9 6.8-12.3A7.6 7.6 0 0 0 12 1.8Zm0 10.4a2.9 2.9 0 1 1 0-5.8 2.9 2.9 0 0 1 0 5.8Z" />);

export const Refresh = ({ size = 18, color = "currentColor" }: P) =>
  svg(size, <g stroke={color} strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M20 11a8 8 0 1 0-2.3 5.7" /><path d="M20 4v7h-7" /></g>);

/** Line icons by name (stroke style, 24×24), used in place of emoji so every platform draws the same glyph. */
const LINE: Record<string, React.ReactNode> = {
  globe: <><circle cx="12" cy="12" r="9" /><path d="M3 12h18M12 3c2.5 2.6 3.8 5.6 3.8 9s-1.3 6.4-3.8 9c-2.5-2.6-3.8-5.6-3.8-9S9.5 5.6 12 3Z" /></>,
  expand: <path d="M14 4h6v6M10 20H4v-6M20 4l-6.5 6.5M4 20l6.5-6.5" />,
  back: <path d="m15 4-8 8 8 8" />,
  check: <path d="m4.5 12.5 5 5 10-11" />,
  bag: <><rect x="4.5" y="7" width="15" height="13" rx="2.5" /><path d="M9 7V4.8c0-.7.5-1.3 1.2-1.3h3.6c.7 0 1.2.6 1.2 1.3V7M9 11v5M15 11v5" /></>,
  person: <><circle cx="12" cy="8" r="3.8" /><path d="M4.5 20.5c.6-3.9 3.6-6.2 7.5-6.2s6.9 2.3 7.5 6.2" /></>,
  personPlus: <><circle cx="10" cy="8" r="3.6" /><path d="M3 20c.6-3.7 3.4-5.8 7-5.8 1.6 0 3 .4 4.1 1.2M19 13v7M15.5 16.5h7" /></>,
  walk: <><circle cx="13" cy="4.3" r="1.8" /><path d="m10 21 2.2-6.2L15 17v4M12.2 14.8l.8-6.3-3.4 1.6L8 13.5M13 8.5l2.2 3 3 1" /></>,
  door: <><path d="M6 21V4.5c0-.8.6-1.5 1.4-1.5h9.2c.8 0 1.4.7 1.4 1.5V21M3.5 21h17" /><circle cx="14.5" cy="12.5" r=".6" fill="currentColor" /></>,
  pushback: <path d="M9 14 4 9l5-5M4 9h10.5a5.5 5.5 0 0 1 0 11H11" />,
  takeoff: <><path d="M3 20.5h18" /><path d="m4 14.5 2.8 1.2c1.2.5 2.6.5 3.8 0l9.6-4.2c1.3-.6 1.5-2.2.2-2.8-1-.5-2.2-.4-3.2.1l-3.3 1.6-6.4-3.6-2 .9 4 4.4-3.4 1.6-2.2-1.2-1.6.7Z" /></>,
  landing: <><path d="M3 20.5h18" /><path d="m3.5 6 1.7-.3 1.6 2.1 3.7.6-1.9-5.6 2.2.3 4.2 6.5 3.6.6c1.1.2 2.1.9 2.4 2 .3 1.4-1 2.3-2.4 2.1l-10.3-1.6c-1.3-.2-2.4-1-3-2.2L3.5 6Z" /></>,
  swap: <path d="M7 4 3 8l4 4M3 8h14M17 12l4 4-4 4M21 16H7" />,
  route: <path d="M3 17c3 0 3-10 6-10s3 10 6 10 3-10 6-10" />,
  clock: <><circle cx="12" cy="12" r="9" /><path d="M12 7v5l3 2" /></>,
  building: <><path d="M4.5 21V5c0-.8.7-1.5 1.5-1.5h8c.8 0 1.5.7 1.5 1.5v16M15.5 9.5H18c.8 0 1.5.7 1.5 1.5v10M3 21h18" /><path d="M8 7.5h4M8 11h4M8 14.5h4" /></>,
  car: <><path d="M4 16.5v-4l1.8-5c.3-.8 1-1.3 1.9-1.3h8.6c.9 0 1.6.5 1.9 1.3l1.8 5v4M4 16.5h16M4 12.5h16M6 16.5V19M18 16.5V19" /><circle cx="7.5" cy="14.5" r=".5" fill="currentColor" /><circle cx="16.5" cy="14.5" r=".5" fill="currentColor" /></>,
  external: <path d="M8 6h10v10M18 6 6 18" />,
  calendar: <><rect x="3.5" y="5" width="17" height="15.5" rx="2.5" /><path d="M3.5 10h17M8 3v4M16 3v4" /></>,
  radar: <><circle cx="12" cy="12" r="9" /><circle cx="12" cy="12" r="4.5" /><path d="M12 12 18.5 5.5" /></>,
  plusCircle: <><circle cx="12" cy="12" r="9" /><path d="M12 8v8M8 12h8" /></>,
  preview: <><rect x="6" y="2.5" width="12" height="19" rx="3" /><path d="M10.5 5h3" /></>,
  sun: <><circle cx="12" cy="12" r="4" /><path d="M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M5.3 18.7l1.4-1.4M17.3 6.7l1.4-1.4" /></>,
  cloud: <path d="M7 19h10.5a4 4 0 0 0 .4-8 6 6 0 0 0-11.6 1.5A3.3 3.3 0 0 0 7 19Z" />,
  cloudSun: <><path d="M8 20h9.5a3.5 3.5 0 0 0 .3-7 5.2 5.2 0 0 0-10-1A3.3 3.3 0 0 0 8 20Z" /><path d="M9.6 7.3A3.6 3.6 0 0 0 4 9.6M6 3.5l.6 1.3M2 8.3l1.3.5" /></>,
  fog: <path d="M4 9h16M3 13h18M5 17h14" />,
  rain: <><path d="M7 15h10.5a4 4 0 0 0 .4-8 6 6 0 0 0-11.6 1.5A3.3 3.3 0 0 0 7 15Z" /><path d="m8 18-1 2.5M12.5 18l-1 2.5M17 18l-1 2.5" /></>,
  snow: <><path d="M7 15h10.5a4 4 0 0 0 .4-8 6 6 0 0 0-11.6 1.5A3.3 3.3 0 0 0 7 15Z" /><path d="M8 19h.01M12 20.5h.01M16 19h.01" strokeWidth="2.6" /></>,
  storm: <><path d="M7 15h10.5a4 4 0 0 0 .4-8 6 6 0 0 0-11.6 1.5A3.3 3.3 0 0 0 7 15Z" /><path d="m12.5 15-2 3.5h3l-2 3.5" /></>,
  message: <path d="M12 4c4.7 0 8.5 3 8.5 6.8s-3.8 6.8-8.5 6.8c-.9 0-1.8-.1-2.6-.3L5 19.5l1-3.6c-1.6-1.2-2.5-3-2.5-5C3.5 7 7.3 4 12 4Z" />,
  map: <path d="M9 4 3.5 6v14L9 18l6 2 5.5-2V4L15 6 9 4ZM9 4v14M15 6v14" />,
  wallet: <><rect x="3" y="6" width="18" height="14" rx="2.5" /><path d="M3 10h18M15.5 14.5h2" /></>,
  camera: <><path d="M4 8.5c0-.8.7-1.5 1.5-1.5h2.3l1.6-2.5h5.2L16.2 7h2.3c.8 0 1.5.7 1.5 1.5v9c0 .8-.7 1.5-1.5 1.5h-13c-.8 0-1.5-.7-1.5-1.5v-9Z" /><circle cx="12" cy="12.8" r="3.4" /></>,
  phone: <path d="M6.6 3.5h2.6l1.3 4.3-2 1.4a11 11 0 0 0 6.3 6.3l1.4-2 4.3 1.3v2.6c0 1-.8 1.8-1.8 1.8C10.4 19.2 4.8 13.6 4.8 5.3c0-1 .8-1.8 1.8-1.8Z" />,
  compass: <><circle cx="12" cy="12" r="9" /><path d="m15.5 8.5-2 5-5 2 2-5 5-2Z" /></>,
  mail: <><rect x="3" y="5.5" width="18" height="13" rx="2.5" /><path d="m3.5 7 8.5 6 8.5-6" /></>,
  music: <><path d="M9 17.5V5.5l11-2v12" /><circle cx="6.5" cy="17.5" r="2.5" /><circle cx="17.5" cy="15.5" r="2.5" /></>,
  flashlight: <path d="M8 3h8v4l-2 3v11h-4V10L8 7V3ZM8 7h8" />,
  close: <path d="M6 6l12 12M18 6 6 18" />,
  tower: <><path d="M8 4h8l1.5 4h-11L8 4ZM6.5 8h11l-1.5 3h-8l-1.5-3Z" /><path d="M9.5 11 9 21M14.5 11l.5 10M7 21h10M12 4V2" /></>,
  ticket: <><path d="M3 8.5V6.5c0-.6.4-1 1-1h16c.6 0 1 .4 1 1v2a2.5 2.5 0 0 0 0 5v2c0 .6-.4 1-1 1H4c-.6 0-1-.4-1-1v-2a2.5 2.5 0 0 0 0-5Z" /><path d="M14.5 6v2M14.5 11v2M14.5 16v2" /></>,
  seat: <><path d="M7 3.5v9.5c0 1 .8 1.8 1.8 1.8h7.7" /><path d="M7 9h4.5c.8 0 1.5.7 1.5 1.5v4.3M16.5 14.8 18.5 21M9.5 14.8 8 21M7.5 18h9" /></>,
  dots: <><circle cx="5.5" cy="12" r="1.2" fill="currentColor" /><circle cx="12" cy="12" r="1.2" fill="currentColor" /><circle cx="18.5" cy="12" r="1.2" fill="currentColor" /></>,
  trash: <><path d="M4 6.5h16M9.5 6.5V4.5c0-.6.4-1 1-1h3c.6 0 1 .4 1 1v2M6 6.5l1 13c0 .6.5 1 1 1h8c.6 0 1-.4 1-1l1-13" /><path d="M10 10.5v6M14 10.5v6" /></>,
  copy: <><rect x="8.5" y="8.5" width="11.5" height="12" rx="2" /><path d="M15.5 8.5V5.5c0-1.1-.9-2-2-2H6c-1.1 0-2 .9-2 2v8.5c0 1.1.9 2 2 2h2.5" /></>,
  bell: <><path d="M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 2h-15l1.5-2Z" /><path d="M10 20.5a2.2 2.2 0 0 0 4 0" /></>,
  star: <path d="m12 3.5 2.6 5.3 5.9.9-4.3 4.1 1 5.8-5.2-2.7-5.2 2.7 1-5.8-4.3-4.1 5.9-.9L12 3.5Z" />,
  bolt: <path d="M13 2.5 5 13.5h6l-1 8 8-11h-6l1-8Z" />,
  history: <><path d="M4 12a8 8 0 1 0 2.4-5.7L4 8.7" /><path d="M4 4v4.7h4.7M12 8v4.5l3 2" /></>,
  lock: <><rect x="5" y="10.5" width="14" height="10" rx="2.2" /><path d="M8 10.5V8a4 4 0 0 1 8 0v2.5" /></>,
  note: <><rect x="4.5" y="3.5" width="15" height="17" rx="2.5" /><path d="M8 8h8M8 12h8M8 16h5" /></>,
  report: <><path d="M4 5.5c0-1.1.9-2 2-2h12c1.1 0 2 .9 2 2v9c0 1.1-.9 2-2 2H9l-5 4v-15Z" /><path d="M12 7v4.5M12 13.8v.1" /></>,
  friendsPlane: <><circle cx="8" cy="8" r="3.3" /><path d="M2.5 19c.5-3.4 2.8-5.4 5.5-5.4 1.4 0 2.6.5 3.6 1.4" /><path d="m13.5 13.5 3.2 1.2 3.3-3.4c.7-.7 1.7-.5 1.7.2 0 .4-.2.8-.5 1.1L18 16l1.3 3.4-1 .8-2.6-2.7-2 2 .1 1.6-.8.6-1-2.3-2.3-1 .6-.8 1.6.1 2-2-2.7-2.6.8-1Z" /></>,
  link: <><path d="M10 14a4.5 4.5 0 0 0 6.4 0l3-3a4.5 4.5 0 0 0-6.4-6.4l-1 1" /><path d="M14 10a4.5 4.5 0 0 0-6.4 0l-3 3a4.5 4.5 0 0 0 6.4 6.4l1-1" /></>,
  sparkle: <path d="M12 3c.6 4.2 2.8 6.4 7 7-4.2.6-6.4 2.8-7 7-.6-4.2-2.8-6.4-7-7 4.2-.6 6.4-2.8 7-7ZM19 15.5c.3 1.6 1 2.3 2.5 2.5-1.5.3-2.2 1-2.5 2.5-.3-1.5-1-2.2-2.5-2.5 1.5-.2 2.2-.9 2.5-2.5Z" />,
  passport: <><rect x="5" y="2.5" width="14" height="19" rx="2" /><circle cx="12" cy="10.5" r="3.6" /><path d="M8.4 10.5h7.2M12 6.9c1 1 1.4 2.2 1.4 3.6s-.4 2.6-1.4 3.6c-1-1-1.4-2.2-1.4-3.6s.4-2.6 1.4-3.6ZM9 17.5h6" /></>,
  moon: <path d="M19.5 14.5A8 8 0 0 1 9.5 4.5a8 8 0 1 0 10 10Z" />,
  appIcon: <><rect x="4" y="4" width="16" height="16" rx="4.5" /><path d="m8.5 15.5 7-7M11 8.5h4.5V13" /></>,
  units: <path d="M5 6h14M8 10h8M5 14h14M9 18h6" />,
  download: <><path d="M12 4v11M7.5 10.5 12 15l4.5-4.5" /><path d="M4.5 16.5v2c0 1.1.9 2 2 2h11c1.1 0 2-.9 2-2v-2" /></>,
  question: <><circle cx="12" cy="12" r="9" /><path d="M9.6 9.3a2.5 2.5 0 0 1 4.8.9c0 1.7-2.4 2.1-2.4 3.6M12 16.8v.1" /></>,
  widget: <><rect x="6" y="2.5" width="12" height="19" rx="3" /><rect x="8.5" y="6" width="3" height="3" rx=".8" /><rect x="12.5" y="6" width="3" height="3" rx=".8" /><rect x="8.5" y="10" width="3" height="3" rx=".8" /></>,
  lockscreen: <><rect x="6" y="2.5" width="12" height="19" rx="3" /><path d="M9 8h6M10 11h4" /></>,
  liveActivity: <><rect x="6" y="2.5" width="12" height="19" rx="3" /><rect x="8" y="13.5" width="8" height="4.5" rx="1.5" /></>,
  enlarge: <path d="M14.5 4H20v5.5M20 4l-6.5 6.5M9.500 20H4v-5.5M4 20l6.5-6.5" />,
  shrink: <path d="M19.500 10.500H14V5M14 10.500 20.500 4M4.500 13.500H10V19M10 13.500 3.500 20" />,
  key: <><circle cx="8" cy="14.5" r="4" /><path d="m11 11.5 8-8M16 6.5l2.5 2.5" /></>,
  code: <path d="m8.5 7-5 5 5 5M15.5 7l5 5-5 5M13.5 4.5l-3 15" />,
  filter: <path d="M4 6h16M7 12h10M10 18h4" />,
  list: <path d="M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01" />,
};

export const Icon = ({ name, size = 20, color = "currentColor", style, strokeWidth = 1.9 }: P & { name: keyof typeof LINE | string; strokeWidth?: number }) =>
  svg(size, <g stroke={color} strokeWidth={strokeWidth} strokeLinecap="round" strokeLinejoin="round">{LINE[name] ?? LINE.globe}</g>, { flex: "none", ...style });

/** iOS-style status bar glyphs: cellular bars, Wi-Fi and battery. */
export const StatusGlyphs = ({ color = "currentColor" }: { color?: string }) => (
  <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }} aria-hidden>
    <svg width="18" height="12" viewBox="0 0 18 12" fill={color}><rect x="0" y="8" width="3" height="4" rx="1" /><rect x="5" y="5.5" width="3" height="6.5" rx="1" /><rect x="10" y="3" width="3" height="9" rx="1" /><rect x="15" y="0" width="3" height="12" rx="1" /></svg>
    <svg width="16" height="12" viewBox="0 0 16 12" fill={color}><path d="M8 2.2c2.4 0 4.6.9 6.2 2.5l1.2-1.2A10.4 10.4 0 0 0 8 .5C5.1.5 2.5 1.6.6 3.5l1.2 1.2A8.7 8.7 0 0 1 8 2.2Zm0 3.4c1.5 0 2.8.6 3.8 1.5L13 5.9A7.1 7.1 0 0 0 8 3.9c-2 0-3.7.8-5 2L4.2 7.1c1-1 2.3-1.5 3.8-1.5Zm0 3.3c-.7 0-1.3.3-1.8.7L8 11.5l1.8-1.9c-.5-.4-1.1-.7-1.8-.7Z" /></svg>
    <svg width="27" height="13" viewBox="0 0 27 13"><rect x=".5" y=".5" width="23" height="12" rx="3.5" fill="none" stroke={color} strokeOpacity=".4" /><rect x="2" y="2" width="17" height="9" rx="2" fill={color} /><path d="M25 4.5v4c.8-.3 1.3-1.1 1.3-2s-.5-1.7-1.3-2Z" fill={color} fillOpacity=".45" /></svg>
  </span>
);
