import { aircraftKey, aircraftSize, hasLivery } from "../aircraft/models";

/** Side view of the real aircraft, nose to the left: in the airline's own paint when there is one, else white with its colour on the fin. */
export function AircraftArt({ model, airline, tail = "#3a7bd5", width = 300, label }: { model?: string | null; tail?: string; width?: number; label?: string; airline?: string }) {
  const key = aircraftKey(model);
  const [w, h] = aircraftSize(key);
  const url = (name: string) => `${import.meta.env.BASE_URL}aircraft/${name}.webp`;
  const painted = hasLivery(key, airline);
  const mask = `url("${url(`${key}-fin`)}") 0 0 / 100% 100% no-repeat`;
  return (
    <div role="img" aria-label={label ?? model ?? "Aircraft"} style={{ position: "relative", isolation: "isolate", width: "100%", maxWidth: width, aspectRatio: `${w} / ${h}` }}>
      <img src={url(painted ? `liveries/${key}-${airline}` : key)} alt="" draggable={false} style={{ display: "block", width: "100%", height: "100%" }} />
      {/* Multiplied over the render, so the fin keeps its own light and shade. */}
      {!painted && <div style={{ position: "absolute", inset: 0, background: tail, mixBlendMode: "multiply", WebkitMask: mask, mask }} />}
    </div>
  );
}
