export interface Airline {
  iata: string;
  icao: string;
  name: string;
  /** Badge background colour. */
  color: string;
  /** Badge text colour. */
  text?: string;
}

// Circle badges use the airline's IATA code on an approximate brand colour.
export const AIRLINES: Airline[] = [
  { iata: "QF", icao: "QFA", name: "Qantas", color: "#E0001B" },
  { iata: "JQ", icao: "JST", name: "Jetstar", color: "#FF5A00" },
  { iata: "VA", icao: "VOZ", name: "Virgin Australia", color: "#5B1F69" },
  { iata: "ZL", icao: "RXA", name: "Rex Airlines", color: "#0B2D5B" },
  { iata: "NZ", icao: "ANZ", name: "Air New Zealand", color: "#111111" },
  { iata: "FJ", icao: "FJI", name: "Fiji Airways", color: "#1B3E6F" },
  { iata: "SQ", icao: "SIA", name: "Singapore Airlines", color: "#1D2E5E", text: "#F2B230" },
  { iata: "TR", icao: "TGW", name: "Scoot", color: "#FFD200", text: "#000000" },
  { iata: "CX", icao: "CPA", name: "Cathay Pacific", color: "#006564" },
  { iata: "EK", icao: "UAE", name: "Emirates", color: "#D71921" },
  { iata: "QR", icao: "QTR", name: "Qatar Airways", color: "#5C0632" },
  { iata: "EY", icao: "ETD", name: "Etihad Airways", color: "#BD8B13" },
  { iata: "TK", icao: "THY", name: "Turkish Airlines", color: "#C8102E" },
  { iata: "BA", icao: "BAW", name: "British Airways", color: "#075AAA" },
  { iata: "VS", icao: "VIR", name: "Virgin Atlantic", color: "#DA0530" },
  { iata: "AF", icao: "AFR", name: "Air France", color: "#002157" },
  { iata: "KL", icao: "KLM", name: "KLM", color: "#00A1DE" },
  { iata: "LH", icao: "DLH", name: "Lufthansa", color: "#05164D", text: "#F9BA00" },
  { iata: "LX", icao: "SWR", name: "Swiss", color: "#E2001A" },
  { iata: "OS", icao: "AUA", name: "Austrian", color: "#E3001B" },
  { iata: "IB", icao: "IBE", name: "Iberia", color: "#D7192D", text: "#FFCC00" },
  { iata: "AY", icao: "FIN", name: "Finnair", color: "#0B1560" },
  { iata: "SK", icao: "SAS", name: "SAS", color: "#000B4F" },
  { iata: "EI", icao: "EIN", name: "Aer Lingus", color: "#006272" },
  { iata: "FR", icao: "RYR", name: "Ryanair", color: "#073590", text: "#F1C933" },
  { iata: "U2", icao: "EZY", name: "easyJet", color: "#FF6600" },
  { iata: "AA", icao: "AAL", name: "American Airlines", color: "#0078D2" },
  { iata: "DL", icao: "DAL", name: "Delta", color: "#003366" },
  { iata: "UA", icao: "UAL", name: "United", color: "#005DAA" },
  { iata: "WN", icao: "SWA", name: "Southwest", color: "#304CB2", text: "#FFBF27" },
  { iata: "AS", icao: "ASA", name: "Alaska Airlines", color: "#01426A" },
  { iata: "B6", icao: "JBU", name: "JetBlue", color: "#003876" },
  { iata: "HA", icao: "HAL", name: "Hawaiian Airlines", color: "#5A2A82" },
  { iata: "AC", icao: "ACA", name: "Air Canada", color: "#D22630" },
  { iata: "WS", icao: "WJA", name: "WestJet", color: "#00A0A8" },
  { iata: "AM", icao: "AMX", name: "Aeroméxico", color: "#0B2343" },
  { iata: "LA", icao: "LAN", name: "LATAM", color: "#1B0088" },
  { iata: "NH", icao: "ANA", name: "ANA", color: "#13448F" },
  { iata: "JL", icao: "JAL", name: "Japan Airlines", color: "#CC0000" },
  { iata: "KE", icao: "KAL", name: "Korean Air", color: "#00A1E4" },
  { iata: "OZ", icao: "AAR", name: "Asiana", color: "#7B6A58" },
  { iata: "CI", icao: "CAL", name: "China Airlines", color: "#9E2A55" },
  { iata: "BR", icao: "EVA", name: "EVA Air", color: "#00704A" },
  { iata: "CA", icao: "CCA", name: "Air China", color: "#C8102E" },
  { iata: "MU", icao: "CES", name: "China Eastern", color: "#00205B" },
  { iata: "CZ", icao: "CSN", name: "China Southern", color: "#0073B7" },
  { iata: "TG", icao: "THA", name: "Thai Airways", color: "#5C2D91" },
  { iata: "MH", icao: "MAS", name: "Malaysia Airlines", color: "#003B7A" },
  { iata: "GA", icao: "GIA", name: "Garuda Indonesia", color: "#00577C" },
  { iata: "PR", icao: "PAL", name: "Philippine Airlines", color: "#003893" },
  { iata: "VN", icao: "HVN", name: "Vietnam Airlines", color: "#005F6A", text: "#E8B33C" },
  { iata: "AI", icao: "AIC", name: "Air India", color: "#DA0E29" },
  { iata: "6E", icao: "IGO", name: "IndiGo", color: "#001B94" },
  { iata: "SA", icao: "SAA", name: "South African Airways", color: "#00205B" },
  { iata: "ET", icao: "ETH", name: "Ethiopian Airlines", color: "#0D7A3E", text: "#FCDD09" },
  { iata: "MS", icao: "MSR", name: "EgyptAir", color: "#002B5C" },
  { iata: "SV", icao: "SVA", name: "Saudia", color: "#006C35" },
  { iata: "AK", icao: "AXM", name: "AirAsia", color: "#FF0000" },
];

const byCode = new Map<string, Airline>();
for (const a of AIRLINES) {
  byCode.set(a.iata, a);
  byCode.set(a.icao, a);
}

/** True for airlines in the list above (each has a logo on the CDN). */
export function isKnownAirline(code: string | undefined | null): boolean {
  return byCode.has((code ?? "").toUpperCase());
}

export function airlineFor(code: string | undefined | null): Airline {
  const c = (code ?? "").toUpperCase();
  return byCode.get(c) ?? { iata: c.slice(0, 2) || "??", icao: c, name: c || "Unknown airline", color: colorFromString(c) };
}

/** Stable colour for airlines not in the list. */
function colorFromString(s: string): string {
  let h = 0;
  for (const ch of s) h = (h * 31 + ch.charCodeAt(0)) % 360;
  return `hsl(${h} 45% 35%)`;
}

/** Splits "QF11", "qf 11" or "QFA11" into airline code + number. */
export function parseFlightNumber(input: string): { airline: string; number: string } | null {
  const m = input.trim().toUpperCase().replace(/\s+/g, "").match(/^([A-Z0-9]{2}[A-Z]?)(\d{1,4}[A-Z]?)$/);
  if (!m) return null;
  const [, airline, number] = m;
  // Accepts IATA ("QF11", "6E123") or ICAO ("QFA11") airline codes.
  return { airline: airlineFor(airline).iata, number };
}
