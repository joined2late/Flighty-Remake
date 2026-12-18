import { useEffect, useState, useSyncExternalStore } from "react";
import type { AppState, Flight, Friend, Settings } from "./types";
import { seed, localDate } from "./demo";
import { mergeLive, OfflineError, refreshEvery, refreshFlight } from "./api";
import { arrTime } from "./flight";
import { notify, remind } from "./more";
import { dayBefore, runMonitors } from "./monitor";
import { favouriteAlerts } from "./outlook";

const KEY = "window-seat:v3";
const VERSION = 3;

function initial(): AppState {
  try {
    const saved = JSON.parse(localStorage.getItem(KEY) ?? "null") as AppState | null;
    if (saved && saved.version === VERSION) {
      // Friends used to hold one flight.
      // Up to December 2026 a forecast was saved as the expected time. Without a real update it is taken out again.
      const clean = (f: Flight): Flight => f.depActual !== undefined ? f : {
        ...f,
        depEst: f.depEst !== undefined && f.depEst === f.depPredicted ? undefined : f.depEst,
        arrEst: f.arrActual === undefined && f.arrEst !== undefined && f.arrEst === f.arrPredicted ? undefined : f.arrEst,
      };
      saved.flights = saved.flights.map(clean);
      return { ...saved, friends: saved.friends.map((x) => (x.flights ? x : { ...x, flights: (x as unknown as { flight?: Flight }).flight ? [(x as unknown as { flight: Flight }).flight] : [] })) };
    }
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

/** The same flight whatever it was added from: number, route and departure day. */
export const tripKey = (f: Flight) => `${f.airline}${f.number}-${f.dep.iata}-${f.arr.iata}-${localDate(f.depSched, f.dep.tz)}`;
const TYPED = ["seat", "seatType", "booking", "cabin", "reason", "notes"] as const;
/** Fills in typed details `f` doesn't have from another copy of the same flight. */
const fill = (f: Flight, from: Flight): Flight => ({ ...f, ...Object.fromEntries(TYPED.filter((k) => f[k] === undefined && from[k] !== undefined).map((k) => [k, from[k]])) });

export const actions = {
  /** Adding a flight that is already here keeps what was typed into it (seat, booking code, notes and so on). */
  addFlight(x: Flight) {
    // One typed in, imported or scanned before is replaced by the one with live data, and never the other way round.
    const old = state.flights.find((y) => y.id === x.id) ?? state.flights.find((y) => tripKey(y) === tripKey(x));
    if (old && x.source === "manual" && old.source !== "manual" && old.source !== "demo") { actions.updateFlight(old.id, { ...fill(old, x), archived: undefined }); return; }
    const f = old ? { ...x, ...Object.fromEntries((["seat", "seatType", "booking", "cabin", "reason", "notes", "leave", "updates"] as const).map((k) => [k, x[k] ?? old[k]])) } as Flight : x;
    set({ ...state, flights: [f, ...state.flights.filter((x) => x.id !== f.id && x.id !== old?.id)] });
  },
  updateFlight(id: string, patch: Partial<Flight>) {
    set({ ...state, flights: state.flights.map((f) => (f.id === id ? { ...f, ...patch } : f)) });
  },
  /** Replaces a flight wherever it is saved: mine or a friend's. */
  applyUpdate(id: string, f: Flight) {
    set({
      ...state,
      flights: state.flights.map((x) => (x.id === id ? f : x)),
      friends: state.friends.map((x) => ({ ...x, flights: x.flights.map((y) => (y.id === id ? f : y)) })),
    });
  },
  removeFlight(id: string) {
    set({ ...state, flights: state.flights.filter((f) => f.id !== id) });
  },
  addFriend(fr: Friend) {
    set({ ...state, friends: [...state.friends, fr] });
  },
  updateFriend(id: string, patch: Partial<Friend>) {
    set({ ...state, friends: state.friends.map((x) => (x.id === id ? { ...x, ...patch } : x)) });
  },
  addFriendFlight(id: string, f: Flight) {
    set({ ...state, friends: state.friends.map((x) => (x.id === id ? { ...x, flights: [f, ...x.flights.filter((y) => y.id !== f.id)] } : x)) });
  },
  removeFriendFlight(flightId: string) {
    set({ ...state, friends: state.friends.map((x) => ({ ...x, flights: x.flights.filter((y) => y.id !== flightId) })) });
  },
  /** Adds imported flights. Ones already saved only get the details they didn't have. Returns how many are new. */
  importFlights(list: Flight[]): number {
    const have = new Set(state.flights.map(tripKey)), given = new Map(list.map((f) => [tripKey(f), f]));
    const add = list.filter((f) => !have.has(tripKey(f)) && have.add(tripKey(f)));
    set({ ...state, flights: [...add, ...state.flights.map((f) => (given.has(tripKey(f)) ? fill(f, given.get(tripKey(f))!) : f))] });
    return add.length;
  },
  removeFriend(id: string) {
    set({ ...state, friends: state.friends.filter((f) => f.id !== id) });
  },
  toggleFavourite(iata: string) {
    const list = state.settings.favourites ?? [];
    set({ ...state, settings: { ...state.settings, favourites: list.includes(iata) ? list.filter((x) => x !== iata) : [...list, iata] } });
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

/** False while the device has no connection. */
export function useOnline(): boolean {
  const [online, setOnline] = useState(navigator.onLine);
  useEffect(() => {
    const on = () => setOnline(navigator.onLine);
    window.addEventListener("online", on);
    window.addEventListener("offline", on);
    return () => { window.removeEventListener("online", on); window.removeEventListener("offline", on); };
  }, []);
  return online;
}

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
export const isActive = (f: Flight, now: number) => !f.archived && arrTime(f) > now - 6 * 3_600_000;

/** Newest saved copy of a flight, mine or a friend's. */
const find = (id: string) => state.flights.find((f) => f.id === id) ?? state.friends.flatMap((x) => x.flights).find((f) => f.id === id);

/** Looks up one flight again and saves the result. Returns false when the provider has no matching flight. */
export async function refreshNow(id: string, manual: boolean): Promise<boolean> {
  const f = find(id);
  if (!f) return false;
  let next: Flight | null = null;
  let offline = false;
  try {
    next = await refreshFlight(f, manual);
  } catch (e) {
    offline = e instanceof OfflineError;
    throw e;
  } finally {
    // Merge into the copy saved now, so edits made while waiting are kept. A failed try still counts as an
    // attempt, so a failing source isn't asked again (and charged) every minute.
    const latest = find(id);
    if (latest && !offline) {
      const merged = next ? mergeLive(latest, next) : { ...latest, checkedAt: Date.now() };
      actions.applyUpdate(id, merged);
      const told = !!next && state.flights.some((x) => x.id === id) && dayBefore(latest, merged);
      const fr = state.friends.find((x) => x.flights.some((y) => y.id === id));
      const news = (merged.updates ?? []).slice((latest.updates ?? []).length);
      if (!told && news.length && latest.notify !== false) notify(`${fr ? `${fr.name}: ` : ""}${latest.airline} ${latest.number} to ${latest.arr.city}`, news.map((x) => x.text).join(". "));
    }
  }
  return next !== null;
}

/** Keeps real flights up to date while the page is open, within the free plans (see `refreshEvery`). */
export function useLiveRefresh() {
  useEffect(() => {
    let busy = false;
    const tick = async () => {
      remind(state.flights);
      if (busy || document.hidden) return;
      busy = true;
      try {
        const now = Date.now();
        for (const f of [...state.flights, ...state.friends.flatMap((x) => x.flights)]) {
          const every = refreshEvery(f, now);
          if (every === null || now - Math.max(f.updatedAt, f.checkedAt ?? 0) < every * 60_000) continue;
          await refreshNow(f.id, false).catch(() => { /* keeps the last good data */ });
        }
        await runMonitors(state.flights, (id, patch) => actions.updateFlight(id, patch)).catch(() => { /* tried again next minute */ });
        await favouriteAlerts(state.settings.favourites ?? [], !!state.settings.favAlerts).catch(() => { /* tried again next minute */ });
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
