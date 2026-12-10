import { useCallback, useEffect, useMemo, useState } from "react";
import { actions, isActive, useAppState, useLiveRefresh, useNow, useOnline } from "./lib/store";
import { loadAirports } from "./data/airports";
import type { Flight } from "./lib/types";
import { depTime, phase } from "./lib/flight";
import { ChromeCtx, type Chrome } from "./components/UI";
import { Home } from "./views/Home";
import { Detail } from "./views/Detail";
import { AddFlight } from "./views/Search";
import { Friends, Passport } from "./views/People";
import { Airports, Prefs, WeatherLayers } from "./views/Prefs";
import { ChooseFriend, SharedFlight } from "./views/More";
import { readShareLink } from "./lib/more";
import { HomeScreen, Island, LockScreen, sampleFlight, type Stage } from "./sim/Sim";
import { Chevron, Icon, People, Plane, Search as SearchIcon, StatusGlyphs } from "./components/Icons";

type Tab = "flights" | "friends" | "passport";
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
  useLiveRefresh();
  useEffect(() => { loadAirports(); }, []);
  const now = useNow(10_000);
  const online = useOnline();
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
  const [sheet, setSheet] = useState<null | "add" | "settings" | "airports" | "weather">(null);
  const [forFriend, setForFriend] = useState<Flight | null>(null);
  const [shared, setShared] = useState<{ flight: Flight; name?: string } | null>(null);
  const [route, setRoute] = useState<{ from: string; to: string; date: string } | undefined>();
  useEffect(() => {
    readShareLink(location.hash).then((x) => { if (x) { setShared(x); history.replaceState(null, "", location.pathname + location.search); } });
  }, []);
  const [profileMenu, setProfileMenu] = useState(false);
  const [mapStyle, setMapStyle] = useState<"standard" | "muted">("standard");
  const [radar, setRadar] = useState(false);
  const [toastMsg, setToastMsg] = useState("");
  const [added, setAdded] = useState<null | "mine" | "friend">(null);
  const [islandOpen, setIslandOpen] = useState(false);

  const toast = useCallback((m: string) => setToastMsg(m), []);
  useEffect(() => {
    if (!toastMsg) return;
    const t = setTimeout(() => setToastMsg(""), 2200);
    return () => clearTimeout(t);
  }, [toastMsg]);
  useEffect(() => {
    if (!added) return;
    const t = setTimeout(() => setAdded(null), 3500);
    return () => clearTimeout(t);
  }, [added]);
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);

  const chrome: Chrome = useMemo(() => ({
    openSettings: () => setSheet("settings"),
    openProfileMenu: () => setProfileMenu(true),
    openAirports: () => setSheet("airports"),
    openWeather: () => setSheet("weather"),
    share: async (text: string) => {
      try {
        if (navigator.share) await navigator.share({ title: "Window Seat", text });
        else { await navigator.clipboard.writeText(text); setToastMsg("Copied"); }
      } catch { /* dismissed */ }
    },
    mapStyle,
    toggleMapStyle: () => setMapStyle((s) => (s === "standard" ? "muted" : "standard")),
    radar,
  }), [mapStyle, radar]);

  const open = useMemo(() => {
    if (!openId) return null;
    if (openId.startsWith("friend:")) {
      const f = state.friends.flatMap((x) => x.flights).find((x) => x.id === openId.slice(7));
      return f ? { f, readOnly: true, friendId: f.id } : null;
    }
    const f = state.flights.find((x) => x.id === openId);
    return f ? { f, readOnly: false, friendId: null } : null;
  }, [openId, state]);

  const mine = featured(state.flights, tick);
  const simFlight = sampleFlight(stage, tick, mine);
  const upcoming = state.flights.filter((f) => isActive(f, tick) && phase(f, tick) !== "landed").sort((a, b) => depTime(a) - depTime(b));
  const simUpcoming = stage === "mine" ? upcoming : simFlight ? [simFlight, ...upcoming.filter((f) => f.id !== simFlight.id)] : upcoming;
  const showIsland = device !== "app" && simFlight && phase(simFlight, tick) !== "cancelled"
    && tick > depTime(simFlight) - 4 * 3600_000 && !(phase(simFlight, tick) === "landed");

  const openApp = () => { setDevice("app"); setTab("flights"); if (stage === "mine" && mine) setOpenId(mine.id); };

  const addFlight = (f: Flight, friend: boolean) => {
    setSheet(null);
    if (friend) {
      setForFriend(f);
    } else {
      actions.addFlight({ ...f, notify: true, liveActivity: true });
      setTab("flights");
      setAdded("mine");
    }
  };

  const friendAdded = () => { setTab("friends"); setAdded("friend"); };
  const sharedToFriends = (x: { flight: Flight; name?: string }) => {
    const fr = state.friends.find((y) => y.name === x.name);
    setShared(null);
    if (!x.name) return setForFriend(x.flight);
    if (fr) actions.addFriendFlight(fr.id, x.flight);
    else actions.addFriend({ id: "f" + Date.now(), name: x.name, color: "#64D2FF", flights: [x.flight] });
    friendAdded();
  };

  const appScreen = () => {
    if (open) {
      return <Detail f={open.f} now={now} settings={state.settings} theme={theme} readOnly={open.readOnly}
        onBack={() => setOpenId(null)} toast={toast} onMoved={setOpenId}
        onAlternates={(from, to, date) => { setOpenId(null); setRoute({ from, to, date }); setSheet("add"); }}
        onFriend={(f) => { setOpenId(null); setForFriend(f); }}
        onDelete={() => (open.friendId ? actions.removeFriendFlight(open.friendId) : actions.removeFlight(open.f.id))} />;
    }
    switch (tab) {
      case "friends":
        return <Friends friends={state.friends} now={now} theme={theme} onOpen={(id) => setOpenId(`friend:${id}`)} />;
      case "passport":
        return <Passport flights={state.flights} now={now} settings={state.settings} theme={theme} onOpen={setOpenId} />;
      default:
        return <Home flights={state.flights} now={now} theme={theme} onOpen={setOpenId} />;
    }
  };

  return (
    <ChromeCtx.Provider value={chrome}>
    <div className={`shell ${device === "app" ? "in-app" : ""}`}>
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
        <div className="statusbar" style={{ color: device === "app" ? (theme === "dark" ? "#fff" : "#000") : "#fff" }}>
          <span className="num">{new Intl.DateTimeFormat("en-AU", { hour: "numeric", minute: "2-digit" }).format(tick).replace(/\s?[ap]m/i, "")}</span>
          <span className="icons"><StatusGlyphs /></span>
        </div>
        {showIsland ? <Island f={simFlight} now={tick} expanded={islandOpen} onToggle={() => setIslandOpen((o) => !o)} /> : <div className="island" />}

        {device === "home" && <HomeScreen f={simFlight} upcoming={simUpcoming} now={tick} dark={theme === "dark"} openApp={openApp} />}
        {device === "lock" && <LockScreen f={simFlight} now={tick} dark={theme === "dark"} openApp={openApp} />}

        {device === "app" && (
          <>
            {appScreen()}

            {!online && !sheet && <div className="offline" role="status"><Icon name="cloud" size={15} strokeWidth={2.2} /> Offline. Showing saved flights.</div>}

            {radar && online && !sheet && (
              <div className="legend">Rain <i style={{ background: "#7ed957" }} /><i style={{ background: "#f5d000" }} /><i style={{ background: "#ff9500" }} /><i style={{ background: "#ff3b30" }} /><i style={{ background: "#c13bd6" }} /> Snow <i style={{ background: "#c9e7ff" }} /><i style={{ background: "#7fb6ff" }} /><i style={{ background: "#3f6fe0" }} /></div>
            )}

            {!open && (
              <nav className="tabbar">
                <div className="pill glass">
                  {([["flights", "My Flights"], ["friends", "Friends"], ["passport", "Passport"]] as const).map(([k, l]) => (
                    <button key={k} className={`tab ${tab === k ? "on" : ""}`} onClick={() => { setTab(k); setAdded(null); }}><span className="ico">{k === "flights" ? <Plane size={20} /> : k === "friends" ? <People size={22} /> : <Icon name="passport" size={21} strokeWidth={2} />}</span>{l}</button>
                  ))}
                </div>
                <button className="round glass" onClick={() => { setRoute(undefined); setSheet("add"); }} aria-label="Search"><SearchIcon size={22} /></button>
              </nav>
            )}

            {added && !open && (
              <button className="added" onClick={() => setAdded(null)}>Added to <b>{added === "mine" ? "My Flights" : "Friends' Flights"}</b> <span style={{ transform: "rotate(90deg)", display: "grid" }}><Chevron size={11} /></span></button>
            )}

            {profileMenu && (
              <>
                <div className="menu-catch" onClick={() => setProfileMenu(false)} />
                <div className="menu" style={{ right: 16, top: 120 }} onClick={() => setProfileMenu(false)}>
                  <div className="mi who"><span className="avatar" style={{ width: 34, height: 34 }}><Icon name="person" size={17} color="#fff" strokeWidth={2.2} /></span><div><b>{state.settings.name || "Window Seat"}</b><span>Flights saved in this browser</span></div></div>
                  <div className="sep" />
                  <button onClick={() => setTab("friends")}><People size={20} /> Manage Friends</button>
                  <button onClick={() => setTab("passport")}><Icon name="passport" size={20} /> My Flight Log</button>
                  <button onClick={() => setSheet("settings")}><Icon name="appIcon" size={20} /> Settings</button>
                </div>
              </>
            )}

            {sheet === "add" && <AddFlight now={now} recent={state.flights} initialRoute={route} onClose={() => { setSheet(null); setRoute(undefined); }} onAdd={addFlight} onKeys={() => { actions.setSettings({ developer: true }); setSheet("settings"); }} toast={toast} />}
            {forFriend && <ChooseFriend f={forFriend} onClose={() => setForFriend(null)} onDone={() => { actions.removeFlight(forFriend.id); setForFriend(null); friendAdded(); }} />}
            {shared && <SharedFlight f={shared.flight} name={shared.name} now={now} onClose={() => setShared(null)}
              onMine={() => { addFlight(shared.flight, false); setShared(null); }} onFriend={() => sharedToFriends(shared)} />}
            {sheet === "settings" && <Prefs settings={state.settings} onClose={() => setSheet(null)} onPreview={() => { setSheet(null); setDevice("home"); }} toast={toast} />}
            {sheet === "weather" && <WeatherLayers radar={radar} onChange={(v) => { setRadar(v); setSheet(null); }} onClose={() => setSheet(null)} />}
            {sheet === "airports" && <Airports flights={state.flights} now={now} onClose={() => setSheet(null)} onOpen={(id) => { setSheet(null); setOpenId(id); }} />}
          </>
        )}
        {toastMsg && <div className="toast glass">{toastMsg}</div>}
      </div>
      </div>
      <div className="hint">Your flights are saved in this browser. Tap the search button to add real flights (your free key goes in Settings, Developer), or load sample flights in Settings (tap your avatar). Switch to Home Screen or Lock Screen to see the widgets, Live Activity and Dynamic Island.</div>
    </div>
    </ChromeCtx.Provider>
  );
}
