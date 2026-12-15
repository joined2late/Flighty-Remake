import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import App from "./App";
import { AircraftArt } from "./components/AircraftArt";
// Windows and Android have no San Francisco, so they get Inter (SIL Open Font License).
import "@fontsource-variable/inter/index.css";
import "./styles.css";
import "./layout.css";

// Keeps the app, the airports and the aircraft images on the device, so it opens without a connection.
if (import.meta.env.PROD && "serviceWorker" in navigator) {
  navigator.serviceWorker.register(`${import.meta.env.BASE_URL}sw.js`).catch(() => { /* private window: online only */ });
  navigator.serviceWorker.ready.then((r) => r.active?.postMessage("save-for-offline"));
}

// Dev-only gallery of the aircraft images: open /?aircraft while running `npm run dev`.
const gallery = import.meta.env.DEV && new URLSearchParams(location.search).has("aircraft");
const models = ["Airbus A319", "Airbus A320neo", "Airbus A321neo", "Airbus A220-300", "B77W", "A21N", "AIRBUS A380-800", "Boeing 747-8", "ATR 42-600", "Boeing 737-800", "Boeing 737 MAX 8", "Boeing 757-200", "Boeing 767-300", "Boeing 787-9", "Boeing 777-300ER", "Airbus A330-300", "Airbus A350-900", "Boeing 747-400", "Airbus A380-800", "Embraer E190", "Bombardier CRJ900", "ATR 72-600", "Dash 8-400"];
const tails = ["#e0001b", "#0b3d91", "#f5a623", "#0e7c3a", "#6b2c91", "#d62e2e"];

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    {gallery ? (
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 16, padding: 20, background: "#2b4f8f" }}>
        {models.map((m, i) => <div key={m} style={{ color: "#fff", fontSize: 13 }}><AircraftArt model={m} tail={tails[i % tails.length]} width={360} />{m}</div>)}
      </div>
    ) : <App />}
  </StrictMode>,
);
