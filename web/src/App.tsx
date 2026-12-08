import { useCallback, useEffect, useMemo, useState } from "react";
import { actions, isActive, useAppState, useNow } from "./lib/store";
import type { Flight } from "./lib/types";
import { depTime, headline, phase, progress } from "./lib/flight";
import { MapView } from "./components/MapView";
import { AirlineBadge } from "./components/AirlineBadge";
import { tint } from "./components/UI";
import { Home } from "./views/Home";
import { Detail } from "./views/Detail";
import { Search } from "./views/Search";
import { Friends, Passport } from "./views/People";
import { Prefs } from "./views/Prefs";
import { HomeScreen, Island, LockScreen, sampleFlight, type Stage } from "./sim/Sim";
import { Close, Icon, People, Plane, Search as SearchIcon, StatusGlyphs } from "./components/Icons";

type Tab = "flights" | "friends" | "passport" | "search";
type Device = "app" | "home" | "lock";

/** The flight that matters right now: in the air, else the next departure. */
function featured(flights: Flight[], now: number): Flight | null {
  const active = flights.filter((f) => isActive(f, now) && phase(f, now) !== "cancelled");
  return active.find((f) => ["enroute", "departed"].includes(phase(f, now)))
    ?? active.filter((f) => phase(f, now) !== "landed").sort((a, b) => depTime(a) - depTime(b))[0]
    ?? null;
}

function useSystemDark() {
  const q = typeof window !== "undefined" ? window.matchMedia("(prefers-color-scheme: dark)") : null;
  const [dark, setDark] = useState(q?.matches ?? false);
  useEffect(() => {
    if (!q) return;
    const on = (e: MediaQueryListEvent) => setDark(e.matches);
    q.addEventListener("change", on);
    return () => q.removeEventListener("change", on);
  }, []);
  return dark;
}

export default function App() {
  const state = useAppState();
  const now = useNow(10_000);
  const tick = useNow(1_000);
  const systemDark = useSystemDark();
  const theme: "light" | "dark" = (state.settings.theme ?? "system") === "system" ? (systemDark ? "dark" : "light") : (state.settings.theme as "light" | "dark");

  const [device, setDevice] = useState<Device>("app");
  // Scale the 402×874 phone down to fit the window without squashing it.
  const calcFit = () => Math.min(1, (window.innerHeight - 120) / 874, (window.innerWidth - 40) / 402);
  const [fit, setFit] = useState(calcFit);
  useEffect(() => {
    const onResize = () => setFit(window.innerWidth <= 520 ? 1 : calcFit());
    onResize();
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);
  const [stage, setStage] = useState<Stage>("mine");
  const [tab, setTab] = useState<Tab>("flights");
  const [openId, setOpenId] = useState<string | null>(null);
  const [fullMap, setFullMap] = useState(false);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [query, setQuery] = useState("");
  const [toastMsg, setToastMsg] = useState("");
  const [islandOpen, setIslandOpen] = useState(false);

  const toast = useCallback((m: string) => setToastMsg(m), []);
  useEffect(() => {
    if (!toastMsg) return;
    const t = setTimeout(() => setToastMsg(""), 2200);
    return () => clearTimeout(t);
  }, [toastMsg]);
  useEffect(() => {
    const on = (e: Event) => setQuery((e as CustomEvent<string>).detail);
    window.addEventListener("ws-search", on);
    return () => window.removeEventListener("ws-search", on);
  }, []);
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);

  const open = useMemo(() => {
    if (!openId) return null;
    if (openId.startsWith("friend:")) {
      const fr = state.friends.find((x) => x.id === openId.slice(7));
      return fr?.flight ? { f: fr.flight, readOnly: true } : null;
    }
    const f = state.flights.find((x) => x.id === openId);
    return f ? { f, readOnly: false } : null;
  }, [openId, state]);

  const mine = featured(state.flights, tick);
  const simFlight = sampleFlight(stage, tick, mine);
  const upcoming = state.flights.filter((f) => isActive(f, tick) && phase(f, tick) !== "landed").sort((a, b) => depTime(a) - depTime(b));
  const simUpcoming = stage === "mine" ? upcoming : simFlight ? [simFlight, ...upcoming.filter((f) => f.id !== simFlight.id)] : upcoming;
  const showIsland = device !== "app" && simFlight && phase(simFlight, tick) !== "cancelled"
    && tick > depTime(simFlight) - 4 * 3600_000 && !(phase(simFlight, tick) === "landed");

  const openApp = () => { setDevice("app"); setTab("flights"); if (stage === "mine" && mine) setOpenId(mine.id); };

  const appScreen = () => {
    if (open) {
      return <Detail f={open.f} now={now} settings={state.settings} theme={theme} readOnly={open.readOnly}
        onBack={() => setOpenId(null)} onExpand={() => setFullMap(true)} toast={toast} />;
    }
    switch (tab) {
      case "friends":
        return <Friends friends={state.friends} now={now} theme={theme} onOpen={(id) => setOpenId(`friend:${id}`)} onExpand={() => setFullMap(true)} />;
      case "passport":
        return <Passport flights={state.flights} now={now} settings={state.settings} theme={theme} onOpen={setOpenId} onExpand={() => setFullMap(true)} />;
      case "search":
        return <Search query={query} now={now} onAdd={(f) => { actions.addFlight(f); setQuery(""); setTab("flights"); setOpenId(f.id); toast(`${f.airline} ${f.number} added`); }} />;
      default:
        return <Home flights={state.flights} now={now} theme={theme} onOpen={setOpenId} onAdd={() => setTab("search")} onSettings={() => setSettingsOpen(true)} onExpand={() => setFullMap(true)} />;
    }
  };

  const mapFlights = open ? [open.f] : tab === "friends" ? state.friends.flatMap((f) => (f.flight ? [f.flight] : [])) : state.flights.filter((f) => isActive(f, now));

  return (
    <div className="shell">
      <div className="controls">
        <div className="seg">
          {([["app", "App"], ["home", "Home Screen"], ["lock", "Lock Screen"]] as const).map(([k, l]) => (
            <button key={k} className={device === k ? "on" : ""} onClick={() => { setDevice(k); setIslandOpen(false); }}>{l}</button>
          ))}
        </div>
        <div className="seg">
          {([["system", "Auto"], ["light", "Light"], ["dark", "Dark"]] as const).map(([k, l]) => (
            <button key={k} className={(state.settings.theme ?? "system") === k ? "on" : ""} onClick={() => actions.setSettings({ theme: k })}>{l}</button>
          ))}
        </div>
        {device !== "app" && (
          <div className="seg">
            {([["mine", "My flight"], ["later", "Later"], ["boarding", "Boarding"], ["air", "In the air"], ["landed", "Landed"]] as const).map(([k, l]) => (
              <button key={k} className={stage === k ? "on" : ""} onClick={() => setStage(k)}>{l}</button>
            ))}
          </div>
        )}
      </div>

      <div className="phone-fit" style={{ width: 402 * fit, height: 874 * fit }}>
      <div className="phone" style={{ transform: fit === 1 ? undefined : `scale(${fit})` }}>
        <div className="statusbar" style={{ color: device === "app" && !open && tab === "search" && theme === "light" ? "#000" : device === "app" ? (theme === "dark" ? "#fff" : "#000") : "#fff" }}>
          <span className="num">{new Intl.DateTimeFormat("en-AU", { hour: "numeric", minute: "2-digit" }).format(tick).replace(/\s?[ap]m/i, "")}</span>
          <span className="icons"><StatusGlyphs /></span>
        </div>
        {showIsland ? <Island f={simFlight} now={tick} expanded={islandOpen} onToggle={() => setIslandOpen((o) => !o)} /> : <div className="island" />}

        {device === "home" && <HomeScreen f={simFlight} upcoming={simUpcoming} now={tick} dark={theme === "dark"} openApp={openApp} />}
        {device === "lock" && <LockScreen f={simFlight} now={tick} dark={theme === "dark"} openApp={openApp} />}

        {device === "app" && (
          <>
            {appScreen()}

            {!open && tab !== "search" && mine && (() => {
              const f = mine;
              const h = f ? headline(f, now) : null;
              return (
                <button className="accessory glass" onClick={() => f && setOpenId(f.id)}>
                  {f && h ? (
                    <>
                      <AirlineBadge code={f.airline} size={26} />
                      <div style={{ flex: 1, minWidth: 0 }}>
                        <div style={{ fontSize: 13, fontWeight: 600 }}>{f.airline} {f.number} · {f.dep.iata} → {f.arr.iata}</div>
                        <div style={{ fontSize: 12, color: tint(h.tone) }}>{h.title}</div>
                      </div>
                      {["enroute", "departed"].includes(phase(f, now)) && (
                        <svg width="28" height="28" viewBox="0 0 36 36"><circle cx="18" cy="18" r="15" fill="none" stroke="var(--tile-strong)" strokeWidth="4" />
                          <circle cx="18" cy="18" r="15" fill="none" stroke={tint(h.tone)} strokeWidth="4" strokeDasharray={`${progress(f, now) * 94} 94`} transform="rotate(-90 18 18)" strokeLinecap="round" /></svg>
                      )}
                    </>
                  ) : <span className="sec" style={{ fontSize: 13, margin: "auto", display: "inline-flex", alignItems: "center", gap: 6 }}><Plane size={13} style={{ transform: "rotate(90deg)" }} /> No flights coming up</span>}
                </button>
              );
            })()}

            {!open && tab !== "search" && (
              <nav className="tabbar">
                <div className="pill glass">
                  {([["flights", "My Flights"], ["friends", "Friends"], ["passport", "Passport"]] as const).map(([k, l]) => (
                    <button key={k} className={`tab ${tab === k ? "on" : ""}`} onClick={() => setTab(k)}><span className="ico">{k === "flights" ? <Plane size={20} /> : k === "friends" ? <People size={22} /> : <Icon name="globe" size={21} strokeWidth={2} />}</span>{l}</button>
                  ))}
                </div>
                <button className="round glass" onClick={() => setTab("search")} aria-label="Search"><SearchIcon size={21} /></button>
              </nav>
            )}
            {!open && tab === "search" && (
              <>
                <button className="search-home glass" onClick={() => setTab("flights")} aria-label="Back to My Flights"><Plane size={20} /></button>
                <div className="searchbar glass">
                  <span className="sec" style={{ display: "grid" }}><SearchIcon size={17} /></span>
                  <input autoFocus value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Flight number, e.g. QF11" />
                  {query && <button className="sec" onClick={() => setQuery("")} aria-label="Clear"><Close size={11} color="currentColor" /></button>}
                </div>
              </>
            )}

            {fullMap && (
              <div className="screen" style={{ zIndex: 75 }}>
                <MapView flights={mapFlights} now={now} bottomInset={40} theme={theme} onSelect={(id) => { setFullMap(false); setOpenId(id); }} />
                <div className="topbar"><button className="gbtn glass" onClick={() => setFullMap(false)} aria-label="Close map"><Close size={13} color="currentColor" /></button><span /></div>
              </div>
            )}
            {settingsOpen && <Prefs settings={state.settings} onClose={() => setSettingsOpen(false)} onPreview={() => { setSettingsOpen(false); setDevice("home"); }} toast={toast} />}
          </>
        )}
        {toastMsg && <div className="toast glass">{toastMsg}</div>}
      </div>
      </div>
      <div className="hint">Your flights are saved in this browser. Add flights with Search, or load sample flights in Settings. Switch to Home Screen or Lock Screen to see the widgets, Live Activity and Dynamic Island (tap the island to expand it).</div>
    </div>
  );
}
