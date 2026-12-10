import { useEffect, useRef } from "react";
import maplibregl, { type GeoJSONSource } from "maplibre-gl";
import "maplibre-gl/dist/maplibre-gl.css";
import type { Flight } from "../lib/types";
import { greatCircle } from "../lib/geo";
import { phase, planePosition, progress } from "../lib/flight";
import { gatesAt, nearAirport } from "../lib/board";

const ROUTE_BLUE = "#2F7BF5";

// Free vector map tiles (no key): a light style and a dark style, recoloured on load.
const STYLES = { light: "https://tiles.openfreemap.org/styles/liberty", dark: "https://tiles.openfreemap.org/styles/dark" };

/** Country outlines that come with the app (Natural Earth, public domain). They show wherever the tiles can't load. */
const WORLD = `${import.meta.env.BASE_URL}world.json`;
const PLAIN: maplibregl.StyleSpecification = { version: 8, sources: {}, layers: [{ id: "background", type: "background", paint: {} }] };

/** The online map style, or a plain one to draw the outlines on when there's no connection. */
const loadStyle = (theme: "light" | "dark"): Promise<maplibregl.StyleSpecification> =>
  fetch(STYLES[theme]).then((r) => (r.ok ? r.json() : PLAIN)).catch(() => PLAIN);

const planeSvg =
  '<svg width="16" height="16" viewBox="0 0 24 24"><path fill="#fff" d="M12 1.6c.9 0 1.5 1.3 1.5 3.1v5l7.8 4.6c.4.2.6.6.6 1v1.2c0 .4-.4.6-.8.5l-7.6-2.4v4.6l2.3 1.7c.2.2.3.4.3.6v1c0 .3-.3.5-.6.4L12 21.8l-3.5 1.1c-.3.1-.6-.1-.6-.4v-1c0-.2.1-.5.3-.6l2.3-1.7v-4.6l-7.6 2.4c-.4.1-.8-.1-.8-.5v-1.2c0-.4.2-.8.6-1l7.8-4.6v-5C10.5 2.9 11.1 1.6 12 1.6Z"/></svg>';

export interface MapProps {
  flights: Flight[];
  now: number;
  selectedId?: string | null;
  bottomInset: number;
  style?: "active" | "history";
  theme?: "light" | "dark";
  /** "standard": bright physical colours (green land, blue sea). "muted": the plain base map. */
  look?: "standard" | "muted" | "passport";
  /** Show the free RainViewer precipitation radar. */
  radar?: boolean;
  /** Bump to re-frame the routes. */
  refit?: number;
  onSelect?: (id: string) => void;
}

/** Latest RainViewer radar frame (free, no key). */
let radarUrl: Promise<string | null> | null = null;
function radarTiles(): Promise<string | null> {
  radarUrl ??= fetch("https://api.rainviewer.com/public/weather-maps.json")
    .then((r) => r.json())
    .then((j) => {
      const frame = j.radar?.past?.[j.radar.past.length - 1];
      return frame ? `${j.host}${frame.path}/256/{z}/{x}/{y}/2/1_1.png` : null;
    })
    .catch(() => null);
  return radarUrl;
}

export function MapView({ flights, now, selectedId, bottomInset, style = "active", theme = "dark", look = "standard", radar = false, refit = 0, onSelect }: MapProps) {
  const themeRef = useRef(theme);
  themeRef.current = theme;
  const lookRef = useRef(look);
  lookRef.current = look;
  const el = useRef<HTMLDivElement>(null);
  const map = useRef<maplibregl.Map | null>(null);
  const ready = useRef(false);
  /** True while the plain offline style is showing. */
  const plain = useRef(false);
  const restyle = useRef(() => {});
  const markers = useRef(new Map<string, maplibregl.Marker>());
  const labels = useRef(new Map<string, maplibregl.Marker>());
  const lastFit = useRef("");
  const latest = useRef({ flights, now, selectedId, bottomInset, style, onSelect, radar });
  latest.current = { flights, now, selectedId, bottomInset, style, onSelect, radar };

  useEffect(() => {
    const m = new maplibregl.Map({
      container: el.current!,
      center: [140, -15],
      zoom: 1.8,
      minZoom: 0.2,
      maxPitch: 60,
      dragRotate: true,
      touchPitch: true,
      attributionControl: { compact: true },
      pitchWithRotate: false,
    });
    map.current = m;
    if (import.meta.env.DEV) (window as unknown as { __map: maplibregl.Map }).__map = m;
    let gone = false;
    const apply = () => {
      const wanted = themeRef.current;
      ready.current = false;
      lastFit.current = "";
      loadStyle(wanted).then((s) => {
        if (gone || wanted !== themeRef.current) return;
        plain.current = s === PLAIN;
        m.setStyle(s);
      });
    };
    restyle.current = apply;
    apply();
    // Gate numbers, once you zoom into an airport of the flight shown. Your own gate is blue.
    const gates: maplibregl.Marker[] = [];
    let gateKey = "";
    const showGates = async () => {
      const { flights, selectedId, style } = latest.current;
      const shown = style === "active" ? (selectedId ? flights.filter((f) => f.id === selectedId) : flights) : [];
      const c = m.getCenter(), one = shown.length === 1 ? shown[0] : undefined;
      const at = one && nearAirport([one.dep, one.arr], { lat: c.lat, lon: c.lng }, m.getZoom());
      const mine = at && (at.iata === one!.dep.iata ? one!.depGate : one!.arrGate), key = at ? `${at.iata}|${mine ?? ""}` : "";
      if (key === gateKey) return;
      gateKey = key;
      gates.splice(0).forEach((g) => g.remove());
      el.current?.classList.toggle("gates", false);
      if (!at) return;
      const list = await gatesAt(at);
      if (gone || gateKey !== key) return;
      if (!list.length) { gateKey = ""; return; }
      for (const g of list) {
        const node = document.createElement("div");
        node.className = g.name === mine ? "gate-label mine" : "gate-label";
        node.textContent = g.name;
        gates.push(new maplibregl.Marker({ element: node }).setLngLat([g.lon, g.lat]).addTo(m));
      }
      el.current?.classList.toggle("gates", true);
    };
    m.on("moveend", showGates);
    const online = () => {
      noTiles.delete(m);
      if (plain.current) apply();
      else recolour(m, themeRef.current, lookRef.current);
    };
    const offline = () => { noTiles.add(m); if (ready.current) recolour(m, themeRef.current, lookRef.current); };
    if (!navigator.onLine) noTiles.add(m);
    window.addEventListener("online", online);
    window.addEventListener("offline", offline);
    m.on("style.load", () => {
      // A real globe: spin it any way, zoom in and it flattens into a street map.
      m.setProjection({ type: lookRef.current === "passport" ? "mercator" : "globe" });
      setAir(m, themeRef.current);
      // Under the tiles, so real coastlines cover it as they arrive.
      m.addSource("world", { type: "geojson", data: WORLD });
      const above = m.getStyle().layers[1]?.id;
      m.addLayer({ id: "world", type: "fill", source: "world" }, above);
      if (plain.current) m.addLayer({ id: "world-borders", type: "line", source: "world", paint: { "line-width": 0.6 } });
      recolour(m, themeRef.current, lookRef.current, true);
      m.addSource("remaining", { type: "geojson", data: empty() });
      m.addSource("flown", { type: "geojson", data: empty() });
      m.addSource("airports", { type: "geojson", data: empty() });
      m.addLayer({ id: "remaining", type: "line", source: "remaining", paint: { "line-color": ["case", ["==", ["get", "ahead"], true], themeRef.current === "dark" ? "#ffffff" : ROUTE_BLUE, ROUTE_BLUE], "line-opacity": 0.85, "line-width": 2.2 }, filter: ["!=", ["get", "ahead"], true], layout: { "line-cap": "round" } });
      // The part still to fly, dashed.
      m.addLayer({ id: "ahead", type: "line", source: "remaining", paint: { "line-color": themeRef.current === "dark" ? "#ffffff" : ROUTE_BLUE, "line-opacity": 0.95, "line-width": 2.6, "line-dasharray": [0.2, 2.2] }, filter: ["==", ["get", "ahead"], true], layout: { "line-cap": "round" } });
      m.addLayer({ id: "flown", type: "line", source: "flown", paint: { "line-color": lookRef.current === "passport" ? "#ffd3a8" : ["get", "color"], "line-width": ["get", "width"], "line-opacity": ["get", "opacity"] }, layout: { "line-cap": "round", "line-join": "round" } });
      m.addLayer({ id: "airports", type: "circle", source: "airports", paint: { "circle-radius": 5, "circle-color": "#fff", "circle-stroke-color": ROUTE_BLUE, "circle-stroke-width": 2.5 } });
      ready.current = true;
      // Keep the attribution collapsed to its (i) button until tapped.
      const fold = () => el.current?.querySelector(".maplibregl-compact-show")?.classList.remove("maplibregl-compact-show");
      fold();
      m.once("idle", fold); // it opens itself again when the first tiles arrive
      setRadar(m, latest.current.radar);
      draw();
    });
    return () => {
      gone = true;
      window.removeEventListener("online", online);
      window.removeEventListener("offline", offline);
      markers.current.forEach((mk) => mk.remove());
      markers.current.clear();
      labels.current.forEach((mk) => mk.remove());
      labels.current.clear();
      m.remove();
    };
  }, []);

  useEffect(() => {
    draw();
  }, [flights, now, selectedId, bottomInset, style]);

  useEffect(() => {
    lastFit.current = "";
    draw();
  }, [refit]);

  useEffect(() => {
    const m = map.current;
    if (m && ready.current) recolour(m, theme, look);
  }, [look]);

  useEffect(() => {
    const m = map.current;
    if (m && ready.current) setRadar(m, radar);
  }, [radar]);

  // Switch between the light and dark map when the theme changes.
  const appliedTheme = useRef(theme);
  useEffect(() => {
    const m = map.current;
    if (!m || appliedTheme.current === theme) return;
    appliedTheme.current = theme;
    restyle.current();
  }, [theme]);

  function draw() {
    const m = map.current;
    if (!m || !ready.current) return;
    const { flights, now, selectedId, bottomInset, style } = latest.current;
    const shown = selectedId ? flights.filter((f) => f.id === selectedId) : flights;

    const flown: GeoJSON.Feature[] = [];
    const remaining: GeoJSON.Feature[] = [];
    const airports = new Map<string, { c: [number, number]; city: string }>();
    const allPts: [number, number][] = [];

    let ref: number | null = null;
    for (const f of shown) {
      const line = greatCircle(f.dep, f.arr);
      // Keep every route on the same "copy" of the world so bounds stay compact.
      ref ??= line[0][0];
      const shift = Math.round((line[0][0] - ref) / 360) * 360;
      if (shift) line.forEach((p) => (p[0] -= shift));
      allPts.push(...line);
      airports.set(f.dep.iata, { c: line[0], city: f.dep.city });
      airports.set(f.arr.iata, { c: line[line.length - 1], city: f.arr.city });
      if (style === "history") {
        flown.push(lineFeature(line, { color: ROUTE_BLUE, width: 2, opacity: 0.85 }));
        continue;
      }
      const t = progress(f, now);
      const cut = Math.max(1, Math.round(t * (line.length - 1)));
      if (t > 0) flown.push(lineFeature(line.slice(0, cut + 1), { color: ROUTE_BLUE, width: 4, opacity: 1 }));
      if (t < 1) remaining.push(lineFeature(line.slice(t > 0 ? cut : 0), { ahead: t > 0 }));
    }
    (m.getSource("flown") as GeoJSONSource).setData(collection(flown));
    (m.getSource("remaining") as GeoJSONSource).setData(collection(remaining));
    (m.getSource("airports") as GeoJSONSource).setData(collection([...airports.entries()].map(([code, a]) => point(a.c, code))));

    // Blue "City | CODE" capsules next to the airports when a single flight is shown.
    const wantLabels = style === "active" && shown.length === 1;
    const keepLabels = new Set<string>();
    if (wantLabels) {
      for (const [code, a] of airports) {
        keepLabels.add(code);
        if (labels.current.has(code)) continue;
        const node = document.createElement("div");
        node.className = "ap-label";
        node.innerHTML = `<span class="c"></span><span class="k"></span>`;
        (node.firstChild as HTMLElement).textContent = a.city;
        (node.lastChild as HTMLElement).textContent = code;
        labels.current.set(code, new maplibregl.Marker({ element: node, anchor: "left", offset: [10, 0] }).setLngLat(a.c).addTo(m));
      }
    }
    labels.current.forEach((mk, id) => {
      if (!keepLabels.has(id)) {
        mk.remove();
        labels.current.delete(id);
      }
    });

    // Plane markers for flights in the air.
    const keep = new Set<string>();
    if (style === "active") {
      for (const f of shown) {
        const p = phase(f, now);
        if (p !== "enroute" && p !== "departed") continue;
        const pos = planePosition(f, now);
        keep.add(f.id);
        let mk = markers.current.get(f.id);
        if (!mk) {
          const node = document.createElement("div");
          node.className = "plane-marker";
          node.innerHTML = `<div class="dot"><span class="ico">${planeSvg}</span></div>`;
          node.addEventListener("click", (e) => {
            e.stopPropagation();
            latest.current.onSelect?.(f.id);
          });
          mk = new maplibregl.Marker({ element: node }).setLngLat([pos.lon, pos.lat]).addTo(m);
          markers.current.set(f.id, mk);
        }
        mk.setLngLat([pos.lon, pos.lat]);
        const node = mk.getElement();
        (node.querySelector(".ico") as HTMLElement).style.transform = `rotate(${pos.heading}deg)`;
        (node.querySelector(".ico") as HTMLElement).style.display = "grid";
      }
    }
    markers.current.forEach((mk, id) => {
      if (!keep.has(id)) {
        mk.remove();
        markers.current.delete(id);
      }
    });

    // Re-frame when what is shown changes (not on every clock tick).
    const key = `${style}|${selectedId ?? ""}|${shown.map((f) => f.id).join(",")}|${bottomInset}`;
    if (key !== lastFit.current && allPts.length) {
      lastFit.current = key;
      const b = new maplibregl.LngLatBounds(allPts[0], allPts[0]);
      allPts.forEach((p) => b.extend(p));
      const top = 80;
      const bottom = Math.min(bottomInset, m.getContainer().clientHeight - top - 120);
      try {
        m.fitBounds(b, { padding: { top, bottom, left: 50, right: wantLabels ? 150 : 90 }, maxZoom: 6, duration: 900 });
      } catch {
        m.easeTo({ center: b.getCenter(), zoom: 0.8, padding: { top, bottom, left: 0, right: 0 }, duration: 900 });
      }
    }
  }

  return <div ref={el} className="map" />;
}

/** Thin glowing edge around the globe. */
function setAir(m: maplibregl.Map, theme: "light" | "dark") {
  m.setSky({
    "sky-color": theme === "dark" ? "#0a1830" : "#8cc4ff", "horizon-color": theme === "dark" ? "#2a5ea8" : "#ffffff",
    "sky-horizon-blend": 0.5, "horizon-fog-blend": 0.5, "fog-ground-blend": 1,
    "atmosphere-blend": ["interpolate", ["linear"], ["zoom"], 0, 0.8, 4, 0.5, 6, 0],
  });
}

/** The land colour each map should end up with (the theme or style can change while tiles are loading). */
const landColour = new WeakMap<maplibregl.Map, string>();
/** Maps without a connection. Their background stays sea, because missing tiles would otherwise look like land. */
const noTiles = new WeakSet<maplibregl.Map>();

/** Physical-map colours like Apple Maps' standard style: bright green land, saturated blue sea. */
function recolour(m: maplibregl.Map, theme: "light" | "dark", look: "standard" | "muted" | "passport", fresh = false) {
  if (look === "passport") {
    for (const l of m.getStyle().layers ?? []) {
      if (l.type === "symbol" || l.type === "line" || l.type === "raster" || l.type === "hillshade" || l.type === "fill-extrusion") m.setLayoutProperty(l.id, "visibility", "none");
      else if (l.type === "fill" && !/water/.test(l.id)) m.setPaintProperty(l.id, "fill-color", "#6a35f0");
    }
    if (m.getLayer("background")) m.setPaintProperty("background", "background-color", noTiles.has(m) || !m.getLayer("water") ? "#200a5e" : "#6a35f0");
    if (m.getLayer("water")) m.setPaintProperty("water", "fill-color", "#200a5e");
    return;
  }
  const paint = (id: string, prop: string, value: unknown) => {
    if (m.getLayer(id)) m.setPaintProperty(id, prop, value);
  };
  const dark = theme === "dark";
  const bright = look === "standard";
  const land = dark ? (bright ? "#24402c" : "#2a2d33") : bright ? "#bfe08a" : "#f1efe9";
  const sea = dark ? (bright ? "#0c2c55" : "#0d1b2e") : bright ? "#3d98e8" : "#a9cdf0";
  // Sea first: the tiles only hold water shapes, so an empty globe would otherwise be all land until they arrive.
  const bare = noTiles.has(m) || !m.getLayer("water");
  paint("background", "background-color", fresh || bare ? sea : land);
  landColour.set(m, bare ? sea : land);
  // The shaded relief would leave the sea pale where its water tile is missing.
  for (const l of m.getStyle().layers ?? []) if (l.type === "raster" && l.id !== "radar") m.setLayoutProperty(l.id, "visibility", noTiles.has(m) ? "none" : "visible");
  paint("world", "fill-color", land);
  paint("world-borders", "line-color", dark ? "#6a6f79" : "#8b8f7a");
  m.once("idle", () => paint("background", "background-color", landColour.get(m) ?? land));
  paint("water", "fill-color", sea);
  paint("waterway", "line-color", sea);
  for (const id of ["landcover_wood", "landuse_park", "landcover_grass", "park"]) paint(id, "fill-color", dark ? "#2c4a33" : bright ? "#9fd36f" : "#e3ead8");
  for (const id of ["landcover_ice_shelf", "landcover_glacier"]) paint(id, "fill-color", dark ? "#3a3d44" : "#f4f7f9");
  paint("landcover_sand", "fill-color", dark ? "#3d3a2e" : bright ? "#f1df9a" : "#efe8d6");
  paint("landuse_residential", "fill-color", dark ? "#33363c" : bright ? "#d8e6b5" : "#ebe8e2");
  for (const id of ["boundary_country_z0-4", "boundary_country_z5-", "boundary_2", "boundary_3"]) paint(id, "line-color", dark ? "#6a6f79" : "#8b8f7a");
  for (const id of ["place_city", "place_city_large", "place_town", "place_country_major", "place_country_minor", "place_country_other", "place_country_1", "place_country_2", "water_name", "water_name_point_label", "water_name_line_label"]) {
    if (!m.getLayer(id)) continue;
    const water = id.startsWith("water");
    paint(id, "text-color", water ? (dark ? "#6f8fb8" : "#1c5aa6") : dark ? "#c8ccd6" : "#3d3d3d");
    paint(id, "text-halo-color", dark ? "rgba(0,0,0,.6)" : "rgba(255,255,255,.7)");
  }
  // Place names in English only (the base style shows two languages, one above the other).
  for (const l of m.getStyle().layers ?? []) {
    if (l.type === "symbol" && /name/.test(JSON.stringify(l.layout?.["text-field"] ?? ""))) m.setLayoutProperty(l.id, "text-field", ["coalesce", ["get", "name:en"], ["get", "name_en"], ["get", "name"]]);
  }
}

async function setRadar(m: maplibregl.Map, on: boolean) {
  if (!on) {
    if (m.getLayer("radar")) m.removeLayer("radar");
    if (m.getSource("radar")) m.removeSource("radar");
    return;
  }
  const url = await radarTiles();
  if (!url || m.getSource("radar")) return;
  m.addSource("radar", { type: "raster", tiles: [url], tileSize: 256, maxzoom: 7, attribution: "Radar: RainViewer" });
  m.addLayer({ id: "radar", type: "raster", source: "radar", paint: { "raster-opacity": 0.7 } }, m.getLayer("remaining") ? "remaining" : undefined);
}

const empty = (): GeoJSON.FeatureCollection => ({ type: "FeatureCollection", features: [] });
const collection = (features: GeoJSON.Feature[]): GeoJSON.FeatureCollection => ({ type: "FeatureCollection", features });
const lineFeature = (coords: [number, number][], props: Record<string, unknown>): GeoJSON.Feature => ({
  type: "Feature", properties: props, geometry: { type: "LineString", coordinates: coords },
});
const point = (c: [number, number], code: string): GeoJSON.Feature => ({
  type: "Feature", properties: { code }, geometry: { type: "Point", coordinates: c },
});
