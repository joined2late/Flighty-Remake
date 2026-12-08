import { useEffect, useState, useSyncExternalStore } from "react";
import type { AppState, Flight, Friend, Settings } from "./types";
import { seed } from "./demo";
import { refreshLive } from "./api";
import { arrTime, depTime } from "./flight";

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
  return { flights: [], friends: [], settings: { mode: "demo", units: "km", theme: "system" }, version: VERSION };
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
  replaceFlight(f: Flight) {
    set({ ...state, flights: state.flights.map((x) => (x.id === f.id ? f : x)) });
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

/**
 * In live mode, refreshes live flights that are within a day of departure or in the air:
 * every 2 minutes while airborne, every 10 minutes otherwise (keeps the free API tier happy).
 */
export function useLiveRefresh() {
  const { flights, settings } = useAppState();
  useEffect(() => {
    if (settings.mode !== "live") return;
    let stopped = false;
    const tick = async () => {
      const now = Date.now();
      for (const f of state.flights) {
        if (f.source !== "live" || !isActive(f, now)) continue;
        if (depTime(f) - now > 24 * 3_600_000) continue;
        const airborne = now > depTime(f) && now < arrTime(f);
        const age = now - f.updatedAt;
        if (age < (airborne ? 2 : 10) * 60_000) continue;
        try {
          const next = await refreshLive(f);
          if (!stopped) actions.replaceFlight(next);
        } catch {
          /* keep the last good data; the detail screen shows when it was updated */
        }
      }
    };
    tick();
    const t = setInterval(tick, 60_000);
    return () => {
      stopped = true;
      clearInterval(t);
    };
  }, [settings.mode, flights.length]);
}
