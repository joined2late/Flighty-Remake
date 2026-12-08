import { defineConfig, loadEnv, type Plugin, type ProxyOptions } from "vite";
import react from "@vitejs/plugin-react";

// The API keys live in .env on this PC and are added here, in the local relay,
// so they never reach the phone's browser.
export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), "");
  const adbKey = env.AERODATABOX_KEY ?? "";
  const adbHost = env.AERODATABOX_HOST || "aerodatabox.p.rapidapi.com";
  const openskyUser = env.OPENSKY_CLIENT_ID ?? "";
  const openskySecret = env.OPENSKY_CLIENT_SECRET ?? "";

  let openskyToken: { value: string; expires: number } | null = null;
  async function getOpenskyToken(): Promise<string | null> {
    if (!openskyUser || !openskySecret) return null;
    if (openskyToken && openskyToken.expires > Date.now() + 30_000) return openskyToken.value;
    const res = await fetch(
      "https://auth.opensky-network.org/auth/realms/opensky-network/protocol/openid-connect/token",
      {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({
          grant_type: "client_credentials",
          client_id: openskyUser,
          client_secret: openskySecret,
        }),
      },
    );
    if (!res.ok) return null;
    const json = (await res.json()) as { access_token: string; expires_in: number };
    openskyToken = { value: json.access_token, expires: Date.now() + json.expires_in * 1000 };
    return openskyToken.value;
  }

  const relay: Plugin = {
    name: "window-seat-relay",
    configureServer(server) {
      server.middlewares.use(handler);
    },
    configurePreviewServer(server) {
      server.middlewares.use(handler);
    },
  };

  async function handler(req: any, res: any, next: () => void) {
    const url: string = req.url ?? "";
    if (url === "/api/health") {
      res.setHeader("Content-Type", "application/json");
      res.end(JSON.stringify({ aerodatabox: !!adbKey, opensky: !!(openskyUser && openskySecret) }));
      return;
    }
    if (url.startsWith("/api/opensky/")) {
      try {
        const token = await getOpenskyToken();
        const upstream = await fetch("https://opensky-network.org/api/" + url.slice("/api/opensky/".length), {
          headers: token ? { Authorization: `Bearer ${token}` } : {},
        });
        res.statusCode = upstream.status;
        res.setHeader("Content-Type", "application/json");
        res.end(await upstream.text());
      } catch (e) {
        res.statusCode = 502;
        res.end(JSON.stringify({ error: String(e) }));
      }
      return;
    }
    next();
  }

  const adbProxy: ProxyOptions = {
    target: `https://${adbHost}`,
    changeOrigin: true,
    rewrite: (p) => p.replace(/^\/api\/adb/, ""),
    headers: { "X-RapidAPI-Key": adbKey, "X-RapidAPI-Host": adbHost },
  };

  return {
    plugins: [react(), relay],
    server: {
      // Inside a Figma Code Layer, Figma supplies the port and host.
      port: process.env.FIGMA ? Number(process.env.PORT) : 5173,
      host: process.env.FIGMA ? process.env.FIGMA_DEV_SERVER_HOST || "0.0.0.0" : true,
      strictPort: Boolean(process.env.FIGMA),
      proxy: { "/api/adb": adbProxy },
    },
    preview: { host: true, port: 4173, proxy: { "/api/adb": adbProxy } },
  };
});
