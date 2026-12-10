import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { offline } from "./scripts/offline.js";

// The page calls the flight data providers directly with keys typed into Settings (see src/lib/api.ts),
// so there is no relay and no key file.
export default defineConfig({
  plugins: [react(), offline()],
  server: {
    // Inside a Figma Code Layer, Figma supplies the port and host.
    port: process.env.FIGMA ? Number(process.env.PORT) : 5173,
    host: process.env.FIGMA ? process.env.FIGMA_DEV_SERVER_HOST || "0.0.0.0" : true,
    strictPort: Boolean(process.env.FIGMA),
  },
  preview: { host: true, port: 4173 },
});
