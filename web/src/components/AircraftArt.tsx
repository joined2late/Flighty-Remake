import { aircraftKey, aircraftSize } from "../aircraft/models";

/** Side view of the real aircraft, nose to the left (the images face right), plain white with the airline's colour on the fin. Length and height are to scale. */
export function AircraftArt({ model, tail = "#3a7bd5", width = 300, label }: { model?: string | null; tail?: string; width?: number; label?: string; airline?: string }) {
  const key = aircraftKey(model);
  const [w, h] = aircraftSize(key);
  const url = (name: string) => `${import.meta.env.BASE_URL}aircraft/${name}.webp`;
  const mask = `url("${url(`${key}-fin`)}") 0 0 / 100% 100% no-repeat`;
  return (
    <div role="img" aria-label={label ?? model ?? "Aircraft"} style={{ transform: "scaleX(-1)", position: "relative", isolation: "isolate", width: "100%", maxWidth: width, aspectRatio: `${w} / ${h}` }}>
      <img src={url(key)} alt="" draggable={false} style={{ display: "block", width: "100%", height: "100%" }} />
      {/* Multiplied over the render, so the fin keeps its own light and shade. */}
      <div style={{ position: "absolute", inset: 0, background: tail, mixBlendMode: "multiply", WebkitMask: mask, mask }} />
    </div>
  );
}
