// Window Seat's offline copy. scripts/offline.js fills in the two lists when the site is built.
const BUILD = "__BUILD__";
const APP = __APP__;   // needed to open the app: saved before this version takes over
const ART = __ART__;   // aircraft images, path -> fingerprint: saved in the background
const STYLES = ["https://tiles.openfreemap.org/styles/liberty", "https://tiles.openfreemap.org/styles/dark"];

const app = `app-${BUILD}`, art = "art", map = "map", misc = "misc";
const abs = (p) => new URL(p, self.registration.scope).href;
const APP_URLS = new Set(APP.map(abs));
const ART_URLS = new Map(Object.entries(ART).map(([p, h]) => [abs(p), `${abs(p)}?v=${h}`]));

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(app)
    .then((c) => c.addAll(APP.map((p) => new Request(abs(p), { cache: "reload" }))))
    .then(() => self.skipWaiting()));
});

self.addEventListener("activate", (e) => {
  e.waitUntil((async () => {
    for (const k of await caches.keys()) if (k.startsWith("app-") && k !== app) await caches.delete(k);
    const keep = new Set(ART_URLS.values()), c = await caches.open(art);
    for (const r of await c.keys()) if (!keep.has(r.url)) await c.delete(r);
    await self.clients.claim();
  })());
});

/** The page asks for this once it's open, so the images never slow down the first visit. */
self.addEventListener("message", (e) => {
  if (e.data !== "save-for-offline") return;
  e.waitUntil((async () => {
    const c = await caches.open(art);
    const missing = [];
    for (const [url, key] of ART_URLS) if (!(await c.match(key))) missing.push([url, key]);
    while (missing.length) {
      await Promise.all(missing.splice(0, 6).map(async ([url, key]) => {
        try { const r = await fetch(url, { cache: "no-cache" }); if (r.ok) await c.put(key, r); } catch { /* next visit */ }
      }));
    }
    const m = await caches.open(map);
    await Promise.all(STYLES.map(async (u) => { if (!(await m.match(u))) await fetch(u).then((r) => r.ok && m.put(u, r)).catch(() => {}); }));
  })());
});

/** The newest page, or the saved one. It isn't saved again here: it may need files this version doesn't have. */
async function page(request) {
  const late = new Promise((_, no) => setTimeout(() => no(new Error("slow")), 4000));
  try { return await Promise.race([fetch(request), late]); } catch {
    return (await (await caches.open(app)).match(abs("index.html"))) ?? fetch(request);
  }
}

async function trim(name, max) {
  const c = await caches.open(name), keys = await c.keys();
  for (const k of keys.slice(0, Math.max(0, keys.length - max))) await c.delete(k);
}

/** Saved copy if there is one, otherwise the network, keeping what comes back. */
async function savedFirst(e, name, key, max) {
  const c = await caches.open(name);
  const hit = await c.match(key);
  if (hit) return hit;
  const r = await fetch(e.request);
  if (r.ok || r.type === "opaque") e.waitUntil(c.put(key, r.clone()).then(() => max && trim(name, max)).catch(() => {}));
  return r;
}

/** The network, or the saved copy when there's no connection or it takes too long. */
async function freshFirst(e, name, key, wait = 5000) {
  const c = await caches.open(name);
  const net = fetch(e.request).then((r) => {
    if (r.ok) e.waitUntil(c.put(key, r.clone()).catch(() => {}));
    return r;
  });
  net.catch(() => {});
  const late = new Promise((ok) => setTimeout(ok, wait));
  try {
    const r = await Promise.race([net, late]);
    if (r) return r;
  } catch { /* offline */ }
  return (await c.match(key)) ?? net;
}

self.addEventListener("fetch", (e) => {
  const { request } = e;
  if (request.method !== "GET") return;
  const url = new URL(request.url);
  const bare = url.origin + url.pathname;

  if (request.mode === "navigate" && url.href.startsWith(self.registration.scope)) return e.respondWith(page(request));
  if (APP_URLS.has(bare)) return e.respondWith(savedFirst(e, app, bare));
  if (ART_URLS.has(bare)) return e.respondWith(savedFirst(e, art, ART_URLS.get(bare)));
  if (url.host === "tiles.openfreemap.org") {
    // The style and the tile index change now and then; the files they point to don't.
    return e.respondWith(/^\/(styles\/|planet$)/.test(url.pathname) ? freshFirst(e, map, bare) : savedFirst(e, map, bare, 900));
  }
  if (url.host === "images.kiwi.com") return e.respondWith(savedFirst(e, misc, bare, 150));
  if (url.host === "vrs-standing-data.adsb.lol") return e.respondWith(freshFirst(e, misc, bare));
  // Flight data providers are never saved here: their addresses can hold the user's key.
});
