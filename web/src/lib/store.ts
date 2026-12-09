import { useEffect, useState, useSyncExternalStore } from "react";
import type { AppState, Flight, Friend, Settings } from "./types";
import { seed } from "./demo";
import { mergeLive, refreshEvery, refreshFlight } from "./api";
import { arrTime } from "./flight";

const KEY = "window-seat:v3";
const VERSION = 3;

function initial(): AppState {
  try {
    const saved = JSON.parse(localStorage.getItem(KEY) ?? "null") as AppState | null;
    if (saved && saved.version === VERSION) return saved;
  } catch {
    /* fall through to a fresh seed */
  }
  // Start empty so people add their own flights; sample data is one tap away in Settings.
  return { flights: [], friends: [], settings: { units: "km", theme: "system" }, version: VERSION };
}

let state: AppState = initial();
const listeners = new Set<() => void>();

function set(next: AppState) {
  state = next;
  localStorage.setItem(KEY, JSON.stringify(state));
  listeners.forEach((l) => l());
}

export function useAppState(): AppState {
  return useSyncExternalStore(
    (l) => (listeners.add(l), () => listeners.delete(l)),
    () => state,
  );
}

export const actions = {
  addFlight(f: Flight) {
    set({ ...state, flights: [f, ...state.flights.filter((x) => x.id !== f.id)] });
  },
  updateFlight(id: string, patch: Partial<Flight>) {
    set({ ...state, flights: state.flights.map((f) => (f.id === id ? { ...f, ...patch } : f)) });
  },
  /** Replaces a flight wherever it is saved: mine or a friend's. */
  applyUpdate(id: string, f: Flight) {
    set({
      ...state,
      flights: state.flights.map((x) => (x.id === id ? f : x)),
      friends: state.friends.map((x) => (x.flight?.id === id ? { ...x, flight: f } : x)),
    });
  },
  removeFlight(id: string) {
    set({ ...state, flights: state.flights.filter((f) => f.id !== id) });
  },
  addFriend(fr: Friend) {
    set({ ...state, friends: [...state.friends, fr] });
  },
  removeFriend(id: string) {
    set({ ...state, friends: state.friends.filter((f) => f.id !== id) });
  },
  setSettings(patch: Partial<Settings>) {
    set({ ...state, settings: { ...state.settings, ...patch } });
  },
  resetDemo() {
    const s = seed(Date.now());
    set({ ...state, ...s });
  },
  clearAll() {
    set({ ...state, flights: [], friends: [] });
  },
};

/** Re-renders every `ms` so countdowns and plane positions move. */
export function useNow(ms = 15_000): number {
  const [now, setNow] = useState(Date.now());
  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), ms);
    return () => clearInterval(t);
  }, [ms]);
  return now;
}

/** Flights that still matter: not yet landed, or landed in the last 6 hours. */
export const isActive = (f: Flight, now: number) => arrTime(f) > now - 6 * 3_600_000;

/** Newest saved copy of a flight, mine or a friend's. */
const find = (id: string) => state.flights.find((f) => f.id === id) ?? state.friends.find((x) => x.flight?.id === id)?.flight;

/** Looks up one flight again and saves the result. Returns false when the provider has no matching flight. */
export async function refreshNow(id: string, manual: boolean): Promise<boolean> {
  const f = find(id);
  if (!f) return false;
  let next: Flight | null = null;
  try {
    next = await refreshFlight(f, manual);
  } finally {
    // Merge into the copy saved now, so edits made while waiting are kept. A failed try still counts as an
    // attempt, so a failing source isn't asked again (and charged) every minute.
    const latest = find(id);
    if (latest) actions.applyUpdate(id, next ? mergeLive(latest, next) : { ...latest, checkedAt: Date.now() });
  }
  return next !== null;
}

/** Keeps real flights up to date while the page is open, within the free plans (see `refreshEvery`). */
export function useLiveRefresh() {
  useEffect(() => {
    let busy = false;
    const tick = async () => {
      if (busy || document.hidden) return;
      busy = true;
      try {
        const now = Date.now();
        for (const f of [...state.flights, ...state.friends.flatMap((x) => (x.flight ? [x.flight] : []))]) {
          const every = refreshEvery(f, now);
          if (every === null || now - Math.max(f.updatedAt, f.checkedAt ?? 0) < every * 60_000) continue;
          await refreshNow(f.id, false).catch(() => { /* keeps the last good data */ });
        }
      } finally {
        busy = false;
      }
    };
    tick();
    const t = setInterval(tick, 60_000);
    document.addEventListener("visibilitychange", tick);
    return () => { clearInterval(t); document.removeEventListener("visibilitychange", tick); };
  }, []);
}
