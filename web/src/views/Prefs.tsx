import type { Settings } from "../lib/types";
import { actions } from "../lib/store";
import { SectionTitle, Switch } from "../components/UI";
import { Icon } from "../components/Icons";

/** Settings sheet: appearance, units, alerts, widgets, Developer mode (same structure as the app). */
export function Prefs({ settings, onClose, onPreview, toast }: { settings: Settings; onClose: () => void; onPreview: () => void; toast: (m: string) => void }) {
  const look = (k: Settings["theme"], label: string, fill: string) => (
    <button key={k} onClick={() => actions.setSettings({ theme: k })} style={{ flex: 1, textAlign: "center" }}>
      <div style={{ height: 84, borderRadius: 14, background: fill, outline: settings.theme === k ? "3px solid var(--blue)" : "1px solid var(--sep)", display: "grid", placeItems: "center" }}>
        <div style={{ width: 40, height: 22, borderRadius: 6, background: k === "dark" ? "rgba(255,255,255,.4)" : "rgba(0,0,0,.18)" }} />
      </div>
      <div style={{ fontSize: 13, marginTop: 6, fontWeight: settings.theme === k ? 600 : 400 }}>{label}</div>
      <div style={{ color: settings.theme === k ? "var(--blue)" : "var(--ter)" }}>{settings.theme === k ? "●" : "○"}</div>
    </button>
  );
  return (
    <>
      <div className="sheet-backdrop" onClick={onClose} />
      <div className="sheet">
        <div className="bar"><span /><h2>Settings</h2><button className="gbtn prominent" style={{ width: 36, height: 36 }} onClick={onClose} aria-label="Done"><Icon name="check" size={17} strokeWidth={2.6} /></button></div>
        <SectionTitle>Appearance</SectionTitle>
        <div className="group" style={{ display: "flex", gap: 10 }}>
          {look("system", "System", "linear-gradient(90deg,#f4f4f6,#1e1e22)")}
          {look("light", "Light", "#f4f4f6")}
          {look("dark", "Dark", "#1e1e22")}
        </div>
        <SectionTitle>Units</SectionTitle>
        <div className="segctl">
          <button className={settings.units === "km" ? "on" : ""} onClick={() => actions.setSettings({ units: "km" })}>Metric (km, °C)</button>
          <button className={settings.units === "mi" ? "on" : ""} onClick={() => actions.setSettings({ units: "mi" })}>Imperial (mi, °F)</button>
        </div>
        <SectionTitle>Widgets</SectionTitle>
        <div className="group rows">
          <button className="row" style={{ color: "var(--blue)" }} onClick={onPreview}><span style={{ display: "flex", alignItems: "center", gap: 10 }}><Icon name="preview" size={18} /> Preview widgets & Live Activity</span></button>
          <div className="row sec" style={{ fontSize: 14 }}>Use the Home Screen and Lock Screen buttons above the phone to see them in place.</div>
        </div>
        <SectionTitle>Flights</SectionTitle>
        <div className="group rows">
          <button className="row" style={{ color: "var(--blue)", fontWeight: 600, justifyContent: "center" }} onClick={() => { actions.resetDemo(); toast("Sample flights loaded"); onClose(); }}>Load sample flights</button>
          <button className="row" style={{ color: "var(--red)", fontWeight: 600, justifyContent: "center" }} onClick={() => { if (confirm("Remove all your flights and friends from this browser?")) { actions.clearAll(); toast("All flights and friends removed"); onClose(); } }}>Remove all flights and friends</button>
        </div>
        <SectionTitle>Developer</SectionTitle>
        <div className="group rows">
          <div className="row"><span className="grow">Developer mode</span><Switch on={!!settings.developer} onChange={(v) => actions.setSettings({ developer: v })} /></div>
          {settings.developer && (
            <>
              <div className="row"><span className="grow">Flight data</span><span className="val">Demo (browser)</span></div>
              <div className="row sec" style={{ fontSize: 14 }}>The iPhone app uses your AviationStack / AeroDataBox keys. This browser demo always uses demo data, so it never spends API calls.</div>
            </>
          )}
        </div>
      </div>
    </>
  );
}
