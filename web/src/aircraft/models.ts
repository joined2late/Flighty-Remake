import data from "./models.json";

// Side views rendered from 3D models of the real aircraft (public/aircraft, see LICENSE.md there).
// models.json is shared with the iPhone app: which image a model name uses, and each image's size in pixels.

const rules = (data.rules as [string, string][]).map(([re, key]) => [new RegExp(re), key] as const);

/** Image key for a model name or type code, such as "Airbus A350-900", "Boeing 737 MAX 8" or "B77W". */
export function aircraftKey(model?: string | null): string {
  const m = (model ?? "").toUpperCase().replace(/\s+/g, " ").trim();
  return rules.find(([re]) => re.test(m))?.[1] ?? "a320neo";
}

export const aircraftSize = (key: string): [number, number] => (data.sizes as unknown as Record<string, [number, number]>)[key];
