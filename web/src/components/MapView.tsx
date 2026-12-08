import { useEffect, useRef } from "react";
import maplibregl, { type GeoJSONSource } from "maplibre-gl";
import "maplibre-gl/dist/maplibre-gl.css";
import type { Flight } from "../lib/types";
import { greatCircle } from "../lib/geo";
import { headline, phase, planePosition, progress } from "../lib/flight";

// Free vector map tiles (no key): a light style and a recoloured dark style.
const STYLES = { light: "https://tiles.openfreemap.org/styles/liberty", dark: "https://tiles.openfreemap.org/styles/dark" };

const TONE_HEX: Record<string, string> = { green: "#30D158", orange: "#FF9F0A", red: "#FF453A", blue: "#0A84FF", neutral: "#0A84FF" };
const planeSvg =
  '<svg width="16" height="16" viewBox="0 0 24 24"><path fill="#fff" d="M12 1.6c.9 0 1.5 1.3 1.5 3.1v5l7.8 4.6c.4.2.6.6.6 1v1.2c0 .4-.4.6-.8.5l-7.6-2.4v4.6l2.3 1.7c.2.2.3.4.3.6v1c0 .3-.3.5-.6.4L12 21.8l-3.5 1.1c-.3.1-.6-.1-.6-.4v-1c0-.2.1-.5.3-.6l2.3-1.7v-4.6l-7.6 2.4c-.4.1-.8-.1-.8-.5v-1.2c0-.4.2-.8.6-1l7.8-4.6v-5C10.5 2.9 11.1 1.6 12 1.6Z"/></svg>';

export interface MapProps {
  flights: Flight[];
  now: number;
  selectedId?: string | null;
  bottomInset: number;
  style?: "active" | "history";
  theme?: "light" | "dark";
  onSelect?: (id: string) => void;
}

export function MapView({ flights, now, selectedId, bottomInset, style = "active", theme = "dark", onSelect }: MapProps) {
  const themeRef = useRef(theme);
  themeRef.current = theme;
  const el = useRef<HTMLDivElement>(null);
  const map = useRef<maplibregl.Map | null>(null);
  const ready = useRef(false);
  const markers = useRef(new Map<string, maplibregl.Marker>());
  const lastFit = useRef("");
  const latest = useRef({ flights, now, selectedId, bottomInset, style, onSelect });
  latest.current = { flights, now, selectedId, bottomInset, style, onSelect };

  useEffect(() => {
    const m = new maplibregl.Map({
      container: el.current!,
      style: STYLES[themeRef.current],
      center: [150, -20],
      zoom: 1.6,
      attributionControl: { compact: true },
      pitchWithRotate: false,
    });
    map.current = m;
    if (import.meta.env.DEV) (window as unknown as { __map: maplibregl.Map }).__map = m;
    m.on("style.load", () => {
      try {
        m.setProjection({ type: "mercator" });
      } catch {
        /* older renderers are flat already */
      }
      // Recolour the dark style: navy sea, grey land, visible borders and labels.
      const paint = (id: string, prop: string, value: unknown) => {
        if (m.getLayer(id) && themeRef.current === "dark") m.setPaintProperty(id, prop, value);
      };
      paint("background", "background-color", "#2a2d33");
      paint("water", "fill-color", "#0d1b2e");
      paint("waterway", "line-color", "#0d1b2e");
      paint("landcover_ice_shelf", "fill-color", "#3a3d44");
      paint("landcover_glacier", "fill-color", "#3a3d44");
      paint("landcover_wood", "fill-color", "#30343a");
      paint("landuse_park", "fill-color", "#30343a");
      paint("landuse_residential", "fill-color", "#33363c");
      paint("boundary_country_z0-4", "line-color", "#5a5f69");
      paint("boundary_country_z5-", "line-color", "#5a5f69");
      paint("boundary_state", "line-color", "#454a52");
      for (const id of ["place_city", "place_city_large", "place_town", "place_country_major", "place_country_minor", "place_country_other", "water_name"]) {
        paint(id, "text-color", id === "water_name" ? "#4d6a8f" : "#b8bcc6");
        if (m.getLayer(id)) m.setLayoutProperty(id, "text-field", ["coalesce", ["get", "name:en"], ["get", "name_en"], ["get", "name"]]);
      }
      m.addSource("remaining", { type: "geojson", data: empty() });
      m.addSource("flown", { type: "geojson", data: empty() });
      m.addSource("airports", { type: "geojson", data: empty() });
      m.addLayer({ id: "remaining", type: "line", source: "remaining", paint: { "line-color": themeRef.current === "dark" ? "#ffffff" : "#3a3a3c", "line-opacity": 0.55, "line-width": 2.5, "line-dasharray": [1.5, 1.5] }, layout: { "line-cap": "round" } });
      m.addLayer({ id: "flown", type: "line", source: "flown", paint: { "line-color": ["get", "color"], "line-width": ["get", "width"], "line-opacity": ["get", "opacity"] }, layout: { "line-cap": "round", "line-join": "round" } });
      m.addLayer({ id: "airports", type: "circle", source: "airports", paint: { "circle-radius": 5, "circle-color": "#fff", "circle-stroke-color": "#1a1a1f", "circle-stroke-width": 2 } });
      m.addLayer({
        id: "airport-labels", type: "symbol", source: "airports",
        layout: { "text-field": ["get", "code"], "text-size": 12, "text-offset": [0, 1.1], "text-anchor": "top", "text-font": ["Noto Sans Bold"] },
        paint: { "text-color": "#fff", "text-halo-color": "#000", "text-halo-width": 1.4 },
      });
      ready.current = true;
      draw();
    });
    return () => {
      markers.current.forEach((mk) => mk.remove());
      markers.current.clear();
      m.remove();
    };
  }, []);

  useEffect(() => {
    draw();
  }, [flights, now, selectedId, bottomInset, style]);

  // Switch between the light and dark map when the theme changes.
  const appliedTheme = useRef(theme);
  useEffect(() => {
    const m = map.current;
    if (!m || appliedTheme.current === theme) return;
    appliedTheme.current = theme;
    ready.current = false;
    lastFit.current = "";
    m.setStyle(STYLES[theme]);
  }, [theme]);

  function draw() {
    const m = map.current;
    if (!m || !ready.current) return;
    const { flights, now, selectedId, bottomInset, style } = latest.current;
    const shown = selectedId ? flights.filter((f) => f.id === selectedId) : flights;

    const flown: GeoJSON.Feature[] = [];
    const remaining: GeoJSON.Feature[] = [];
    const airports = new Map<string, GeoJSON.Feature>();
    const allPts: [number, number][] = [];

    let ref: number | null = null;
    for (const f of shown) {
      const line = greatCircle(f.dep, f.arr);
      // Keep every route on the same "copy" of the world so bounds stay compact.
      ref ??= line[0][0];
      const shift = Math.round((line[0][0] - ref) / 360) * 360;
      if (shift) line.forEach((p) => (p[0] -= shift));
      allPts.push(...line);
      airports.set(f.dep.iata, point(line[0], f.dep.iata));
      airports.set(f.arr.iata, point(line[line.length - 1], f.arr.iata));
      if (style === "history") {
        flown.push(lineFeature(line, { color: "#0A84FF", width: 2, opacity: 0.6 }));
        continue;
      }
      const t = progress(f, now);
      const cut = Math.max(1, Math.round(t * (line.length - 1)));
      const color = TONE_HEX[headline(f, now).tone];
      if (t > 0) flown.push(lineFeature(line.slice(0, cut + 1), { color, width: 3.5, opacity: 1 }));
      if (t < 1) remaining.push(lineFeature(line.slice(t > 0 ? cut : 0), {}));
    }
    (m.getSource("flown") as GeoJSONSource).setData(collection(flown));
    (m.getSource("remaining") as GeoJSONSource).setData(collection(remaining));
    (m.getSource("airports") as GeoJSONSource).setData(collection([...airports.values()]));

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
        const col = TONE_HEX[headline(f, now).tone];
        node.classList.toggle("live", pos.live);
        node.style.color = col;
        (node.querySelector(".dot") as HTMLElement).style.background = col;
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
    const key = `${style}|${selectedId ?? ""}|${shown.map((f) => f.id).join(",")}|${Math.round(bottomInset / 40)}`;
    if (key !== lastFit.current && allPts.length) {
      lastFit.current = key;
      const b = new maplibregl.LngLatBounds(allPts[0], allPts[0]);
      allPts.forEach((p) => b.extend(p));
      const top = 70;
      const bottom = Math.min(bottomInset + 30, m.getContainer().clientHeight - top - 80);
      const wide = b.getEast() - b.getWest() > 150 || b.getNorth() - b.getSouth() > 80;
      const world = () => m.easeTo({ center: b.getCenter(), zoom: 1.3, padding: { top, bottom, left: 0, right: 0 }, duration: 900 });
      if (wide) {
        // Routes all over the world: show the whole flat map centred on them.
        world();
      } else {
        try {
          m.fitBounds(b, { padding: { top, bottom, left: 40, right: 40 }, maxZoom: 6.5, duration: 900 });
          if (m.getZoom() < 1.3) world();
        } catch {
          world();
        }
      }
    }
  }

  return <div ref={el} className="map" />;
}

const empty = (): GeoJSON.FeatureCollection => ({ type: "FeatureCollection", features: [] });
const collection = (features: GeoJSON.Feature[]): GeoJSON.FeatureCollection => ({ type: "FeatureCollection", features });
const lineFeature = (coords: [number, number][], props: Record<string, unknown>): GeoJSON.Feature => ({
  type: "Feature", properties: props, geometry: { type: "LineString", coordinates: coords },
});
const point = (c: [number, number], code: string): GeoJSON.Feature => ({
  type: "Feature", properties: { code }, geometry: { type: "Point", coordinates: c },
});
