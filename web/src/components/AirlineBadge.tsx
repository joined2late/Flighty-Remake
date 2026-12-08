import { airlineFor } from "../data/airlines";

/** Circle badge for an airline: brand colour with its IATA code. */
export function AirlineBadge({ code, size = 40 }: { code: string; size?: number }) {
  const a = airlineFor(code);
  return (
    <div
      className="badge"
      title={a.name}
      style={{ width: size, height: size, background: a.color, color: a.text ?? "#fff", fontSize: Math.round(size * 0.36) }}
    >
      {a.iata}
    </div>
  );
}
