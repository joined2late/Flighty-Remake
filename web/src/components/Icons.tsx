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
