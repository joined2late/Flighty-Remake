import type { Place } from "./types";

// maps.apple.com links open the Apple Maps app on iPhone (and Apple Maps on the web elsewhere).

export function appleMapsAirport(p: Place): string {
  const q = encodeURIComponent(`${p.name} Airport ${p.city}`.replace(/Airport Airport/, "Airport"));
  return `https://maps.apple.com/?q=${q}&ll=${p.lat},${p.lon}&z=13`;
}

export function appleMapsDirections(p: Place): string {
  return `https://maps.apple.com/?daddr=${p.lat},${p.lon}&dirflg=d`;
}

export function appleMapsPoint(lat: number, lon: number, label: string): string {
  return `https://maps.apple.com/?ll=${lat},${lon}&q=${encodeURIComponent(label)}&t=k&z=6`;
}
