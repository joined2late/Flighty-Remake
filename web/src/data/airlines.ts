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
  { iata: "D7", icao: "XAX", name: "AirAsia X", color: "#C8102E" },
  { iata: "3K", icao: "JSA", name: "Jetstar Asia", color: "#FF5A00" },
  { iata: "GK", icao: "JJP", name: "Jetstar Japan", color: "#FF5A00" },
  { iata: "HO", icao: "DKH", name: "Juneyao Air", color: "#8E1B3A" },
  { iata: "HU", icao: "CHH", name: "Hainan Airlines", color: "#C8102E" },
  { iata: "3U", icao: "CSC", name: "Sichuan Airlines", color: "#C8102E" },
  { iata: "MF", icao: "CXA", name: "XiamenAir", color: "#00529B" },
  { iata: "ZH", icao: "CSZ", name: "Shenzhen Airlines", color: "#A6192E" },
  { iata: "9C", icao: "CQH", name: "Spring Airlines", color: "#00934B" },
  { iata: "FM", icao: "CSH", name: "Shanghai Airlines", color: "#B5121B" },
  { iata: "SC", icao: "CDG", name: "Shandong Airlines", color: "#C8102E" },
  { iata: "GS", icao: "GCR", name: "Tianjin Airlines", color: "#C8102E" },
  { iata: "JD", icao: "CBJ", name: "Capital Airlines", color: "#C8102E" },
  { iata: "HX", icao: "CRK", name: "Hong Kong Airlines", color: "#C8102E" },
  { iata: "UO", icao: "HKE", name: "HK Express", color: "#6A2C91" },
  { iata: "JX", icao: "SJX", name: "Starlux", color: "#8C6A3F" },
  { iata: "IT", icao: "TTW", name: "Tigerair Taiwan", color: "#F58220" },
  { iata: "NX", icao: "AMU", name: "Air Macau", color: "#C8102E" },
  { iata: "VJ", icao: "VJC", name: "VietJet Air", color: "#E31B23" },
  { iata: "QH", icao: "BAV", name: "Bamboo Airways", color: "#1F6F43" },
  { iata: "PG", icao: "BKP", name: "Bangkok Airways", color: "#0066B3" },
  { iata: "FD", icao: "AIQ", name: "Thai AirAsia", color: "#E4002B" },
  { iata: "SL", icao: "TLM", name: "Thai Lion Air", color: "#B5121B" },
  { iata: "VZ", icao: "TVJ", name: "Thai VietJet", color: "#E31B23" },
  { iata: "QZ", icao: "AWQ", name: "Indonesia AirAsia", color: "#E4002B" },
  { iata: "JT", icao: "LNI", name: "Lion Air", color: "#E31B23" },
  { iata: "ID", icao: "BTK", name: "Batik Air", color: "#8C1D40" },
  { iata: "OD", icao: "MXD", name: "Batik Air Malaysia", color: "#8C1D40" },
  { iata: "QG", icao: "CTV", name: "Citilink", color: "#3DAE2B" },
  { iata: "5J", icao: "CEB", name: "Cebu Pacific", color: "#F7B500", text: "#000000" },
  { iata: "Z2", icao: "APG", name: "Philippines AirAsia", color: "#E4002B" },
  { iata: "BI", icao: "RBA", name: "Royal Brunei", color: "#F2C400", text: "#000000" },
  { iata: "UL", icao: "ALK", name: "SriLankan Airlines", color: "#0B4EA2" },
  { iata: "MM", icao: "APJ", name: "Peach", color: "#C6007E" },
  { iata: "7C", icao: "JJA", name: "Jeju Air", color: "#FF6A00" },
  { iata: "LJ", icao: "JNA", name: "Jin Air", color: "#6CB33F" },
  { iata: "TW", icao: "TWB", name: "T'way Air", color: "#D7282F" },
  { iata: "BX", icao: "ABL", name: "Air Busan", color: "#0067B1" },
  { iata: "IX", icao: "AXB", name: "Air India Express", color: "#E4002B" },
  { iata: "SG", icao: "SEJ", name: "SpiceJet", color: "#E31B23" },
  { iata: "QP", icao: "AKJ", name: "Akasa Air", color: "#FF6900" },
  { iata: "UK", icao: "VTI", name: "Vistara", color: "#4B2D73" },
  { iata: "BG", icao: "BBC", name: "Biman Bangladesh", color: "#006A4E" },
  { iata: "PK", icao: "PIA", name: "Pakistan International", color: "#00573F" },
  { iata: "FZ", icao: "FDB", name: "flydubai", color: "#F26B21" },
  { iata: "G9", icao: "ABY", name: "Air Arabia", color: "#C8102E" },
  { iata: "WY", icao: "OMA", name: "Oman Air", color: "#B2955D" },
  { iata: "GF", icao: "GFA", name: "Gulf Air", color: "#A67C00" },
  { iata: "KU", icao: "KAC", name: "Kuwait Airways", color: "#0067B1" },
  { iata: "RJ", icao: "RJA", name: "Royal Jordanian", color: "#1E1E1E" },
  { iata: "ME", icao: "MEA", name: "Middle East Airlines", color: "#00693C" },
  { iata: "LY", icao: "ELY", name: "El Al", color: "#0033A0" },
  { iata: "XY", icao: "KNE", name: "flynas", color: "#00A19A" },
  { iata: "PC", icao: "PGT", name: "Pegasus", color: "#F9B000", text: "#000000" },
  { iata: "SU", icao: "AFL", name: "Aeroflot", color: "#00256A" },
  { iata: "TP", icao: "TAP", name: "TAP Air Portugal", color: "#00A14B" },
  { iata: "AZ", icao: "ITY", name: "ITA Airways", color: "#003B7A" },
  { iata: "LO", icao: "LOT", name: "LOT Polish Airlines", color: "#11397E" },
  { iata: "SN", icao: "BEL", name: "Brussels Airlines", color: "#003A70" },
  { iata: "EW", icao: "EWG", name: "Eurowings", color: "#8E1D5B" },
  { iata: "4Y", icao: "OCN", name: "Discover Airlines", color: "#0A2240" },
  { iata: "W6", icao: "WZZ", name: "Wizz Air", color: "#C6007E" },
  { iata: "VY", icao: "VLG", name: "Vueling", color: "#F2C400", text: "#000000" },
  { iata: "UX", icao: "AEA", name: "Air Europa", color: "#005AA9" },
  { iata: "TO", icao: "TVF", name: "Transavia France", color: "#00A651" },
  { iata: "HV", icao: "TRA", name: "Transavia", color: "#00A651" },
  { iata: "DY", icao: "NOZ", name: "Norwegian", color: "#D81939" },
  { iata: "A3", icao: "AEE", name: "Aegean", color: "#00376E" },
  { iata: "OK", icao: "CSA", name: "Czech Airlines", color: "#00529B" },
  { iata: "RO", icao: "ROT", name: "TAROM", color: "#003B7A" },
  { iata: "JU", icao: "ASL", name: "Air Serbia", color: "#0C2340" },
  { iata: "OU", icao: "CTN", name: "Croatia Airlines", color: "#003B7A" },
  { iata: "FI", icao: "ICE", name: "Icelandair", color: "#003A70" },
  { iata: "LS", icao: "EXS", name: "Jet2", color: "#E4002B" },
  { iata: "BY", icao: "TOM", name: "TUI Airways", color: "#70CBF4", text: "#000000" },
  { iata: "AT", icao: "RAM", name: "Royal Air Maroc", color: "#C8102E" },
  { iata: "TU", icao: "TAR", name: "Tunisair", color: "#E2001A" },
  { iata: "KQ", icao: "KQA", name: "Kenya Airways", color: "#C8102E" },
  { iata: "WB", icao: "RWD", name: "RwandAir", color: "#00529B" },
  { iata: "NF", icao: "AVN", name: "Air Vanuatu", color: "#F2A900" },
  { iata: "PX", icao: "ANG", name: "Air Niugini", color: "#C8102E" },
  { iata: "SB", icao: "ACI", name: "Aircalin", color: "#00529B" },
  { iata: "TN", icao: "THT", name: "Air Tahiti Nui", color: "#0091B3" },
  { iata: "IE", icao: "SOL", name: "Solomon Airlines", color: "#00529B" },
  { iata: "F9", icao: "FFT", name: "Frontier", color: "#00643E" },
  { iata: "NK", icao: "NKS", name: "Spirit", color: "#FFEC00", text: "#000000" },
  { iata: "G4", icao: "AAY", name: "Allegiant", color: "#00529B" },
  { iata: "SY", icao: "SCX", name: "Sun Country", color: "#F26B21" },
  { iata: "TS", icao: "TSC", name: "Air Transat", color: "#00A3E0" },
  { iata: "PD", icao: "POE", name: "Porter", color: "#0B2343" },
  { iata: "Y4", icao: "VOI", name: "Volaris", color: "#A3238E" },
  { iata: "VB", icao: "VIV", name: "Viva", color: "#78BE20" },
  { iata: "CM", icao: "CMP", name: "Copa Airlines", color: "#0060A9" },
  { iata: "AV", icao: "AVA", name: "Avianca", color: "#E4002B" },
  { iata: "G3", icao: "GLO", name: "Gol", color: "#FF6A00" },
  { iata: "AD", icao: "AZU", name: "Azul", color: "#0B2D6B" },
  { iata: "AR", icao: "ARG", name: "Aerolíneas Argentinas", color: "#00A1DE" },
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
