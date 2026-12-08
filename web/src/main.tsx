import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import App from "./App";
import { AircraftArt } from "./components/AircraftArt";
import "./styles.css";

// Dev-only gallery of the aircraft drawings: open /?aircraft while running `npm run dev`.
const gallery = import.meta.env.DEV && new URLSearchParams(location.search).has("aircraft");
const models = ["Boeing 737-800", "Airbus A350-900", "Boeing 747-400", "Airbus A380-800", "Bombardier CRJ900", "ATR 72-600"];

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    {gallery ? (
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 16, padding: 20, background: "#2b4f8f" }}>
        {models.map((m, i) => <div key={m} style={{ color: "#fff" }}><AircraftArt model={m} tail={["#e0001b", "#0b3d91", "#f5a623", "#0e7c3a", "#6b2c91", "#d62e2e"][i]} width={360} />{m}</div>)}
      </div>
    ) : <App />}
  </StrictMode>,
);
