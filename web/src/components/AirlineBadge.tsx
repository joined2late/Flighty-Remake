import { useState } from "react";
import { airlineFor, isKnownAirline } from "../data/airlines";

/** Square tail logos from Kiwi.com's public image CDN (free, no key). */
export const logoURL = (iata: string) => `https://images.kiwi.com/airlines/128x128/${iata}.png`;

/**
 * Circle badge for an airline: its logo on white, or the IATA code on a brand colour
 * when the airline isn't in the list or the logo fails to load.
 */
export function AirlineBadge({ code, size = 40 }: { code: string; size?: number }) {
  const a = airlineFor(code);
  const [failed, setFailed] = useState(false);
  const logo = isKnownAirline(code) && !failed;
  return (
    <div
      className="badge"
      title={a.name}
      style={{
        width: size, height: size, fontSize: Math.round(size * 0.36),
        background: logo ? "#fff" : a.color, color: a.text ?? "#fff", overflow: "hidden",
      }}
    >
      {logo ? (
        <img src={logoURL(a.iata)} alt={a.name} width={size} height={size} loading="lazy" draggable={false}
          style={{ width: "84%", height: "84%", objectFit: "contain" }} onError={() => setFailed(true)} />
      ) : a.iata}
    </div>
  );
}
