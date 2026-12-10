export interface Airport {
  iata: string;
  name: string;
  city: string;
  country: string;
  icao?: string;
  lat: number;
  lon: number;
  /** IANA time zone, used to show local times. */
  tz: string;
}

// [iata, name, city, country, lat, lon, tz]
const RAW: [string, string, string, string, number, number, string][] = [
  ["SYD", "Sydney Kingsford Smith", "Sydney", "AU", -33.9461, 151.1772, "Australia/Sydney"],
  ["MEL", "Melbourne Tullamarine", "Melbourne", "AU", -37.6733, 144.8433, "Australia/Melbourne"],
  ["BNE", "Brisbane", "Brisbane", "AU", -27.3842, 153.1175, "Australia/Brisbane"],
  ["PER", "Perth", "Perth", "AU", -31.9403, 115.9669, "Australia/Perth"],
  ["ADL", "Adelaide", "Adelaide", "AU", -34.945, 138.5306, "Australia/Adelaide"],
  ["OOL", "Gold Coast", "Gold Coast", "AU", -28.1644, 153.5047, "Australia/Brisbane"],
  ["CBR", "Canberra", "Canberra", "AU", -35.3069, 149.195, "Australia/Sydney"],
  ["HBA", "Hobart", "Hobart", "AU", -42.8361, 147.5103, "Australia/Hobart"],
  ["CNS", "Cairns", "Cairns", "AU", -16.8858, 145.7553, "Australia/Brisbane"],
  ["DRW", "Darwin", "Darwin", "AU", -12.4147, 130.8769, "Australia/Darwin"],
  ["AKL", "Auckland", "Auckland", "NZ", -37.0081, 174.7917, "Pacific/Auckland"],
  ["WLG", "Wellington", "Wellington", "NZ", -41.3272, 174.8053, "Pacific/Auckland"],
  ["CHC", "Christchurch", "Christchurch", "NZ", -43.4894, 172.5322, "Pacific/Auckland"],
  ["ZQN", "Queenstown", "Queenstown", "NZ", -45.0211, 168.7392, "Pacific/Auckland"],
  ["NAN", "Nadi", "Nadi", "FJ", -17.7554, 177.4431, "Pacific/Fiji"],
  ["NOU", "Nouméa La Tontouta", "Nouméa", "NC", -22.0146, 166.2129, "Pacific/Noumea"],
  ["DPS", "Bali Ngurah Rai", "Denpasar", "ID", -8.7482, 115.1675, "Asia/Makassar"],
  ["CGK", "Soekarno–Hatta", "Jakarta", "ID", -6.1256, 106.6559, "Asia/Jakarta"],
  ["SIN", "Singapore Changi", "Singapore", "SG", 1.3644, 103.9915, "Asia/Singapore"],
  ["KUL", "Kuala Lumpur", "Kuala Lumpur", "MY", 2.7456, 101.7099, "Asia/Kuala_Lumpur"],
  ["BKK", "Suvarnabhumi", "Bangkok", "TH", 13.69, 100.7501, "Asia/Bangkok"],
  ["HKT", "Phuket", "Phuket", "TH", 8.1132, 98.3169, "Asia/Bangkok"],
  ["SGN", "Tan Son Nhat", "Ho Chi Minh City", "VN", 10.8188, 106.6519, "Asia/Ho_Chi_Minh"],
  ["HAN", "Noi Bai", "Hanoi", "VN", 21.2212, 105.8072, "Asia/Ho_Chi_Minh"],
  ["MNL", "Ninoy Aquino", "Manila", "PH", 14.5086, 121.0194, "Asia/Manila"],
  ["HKG", "Hong Kong", "Hong Kong", "HK", 22.308, 113.9185, "Asia/Hong_Kong"],
  ["TPE", "Taoyuan", "Taipei", "TW", 25.0797, 121.2342, "Asia/Taipei"],
  ["PVG", "Pudong", "Shanghai", "CN", 31.1443, 121.8083, "Asia/Shanghai"],
  ["PEK", "Beijing Capital", "Beijing", "CN", 40.0799, 116.6031, "Asia/Shanghai"],
  ["CAN", "Baiyun", "Guangzhou", "CN", 23.3924, 113.2988, "Asia/Shanghai"],
  ["ICN", "Incheon", "Seoul", "KR", 37.4602, 126.4407, "Asia/Seoul"],
  ["NRT", "Narita", "Tokyo", "JP", 35.772, 140.3929, "Asia/Tokyo"],
  ["HND", "Haneda", "Tokyo", "JP", 35.5494, 139.7798, "Asia/Tokyo"],
  ["KIX", "Kansai", "Osaka", "JP", 34.4347, 135.244, "Asia/Tokyo"],
  ["DEL", "Indira Gandhi", "Delhi", "IN", 28.5562, 77.1, "Asia/Kolkata"],
  ["BOM", "Chhatrapati Shivaji", "Mumbai", "IN", 19.0896, 72.8656, "Asia/Kolkata"],
  ["DXB", "Dubai", "Dubai", "AE", 25.2532, 55.3657, "Asia/Dubai"],
  ["AUH", "Abu Dhabi", "Abu Dhabi", "AE", 24.433, 54.6511, "Asia/Dubai"],
  ["DOH", "Hamad", "Doha", "QA", 25.2731, 51.6081, "Asia/Qatar"],
  ["IST", "Istanbul", "Istanbul", "TR", 41.2753, 28.7519, "Europe/Istanbul"],
  ["LHR", "Heathrow", "London", "GB", 51.47, -0.4543, "Europe/London"],
  ["LGW", "Gatwick", "London", "GB", 51.1537, -0.1821, "Europe/London"],
  ["MAN", "Manchester", "Manchester", "GB", 53.3537, -2.275, "Europe/London"],
  ["DUB", "Dublin", "Dublin", "IE", 53.4264, -6.2499, "Europe/Dublin"],
  ["CDG", "Charles de Gaulle", "Paris", "FR", 49.0097, 2.5479, "Europe/Paris"],
  ["AMS", "Schiphol", "Amsterdam", "NL", 52.3105, 4.7683, "Europe/Amsterdam"],
  ["FRA", "Frankfurt", "Frankfurt", "DE", 50.0379, 8.5622, "Europe/Berlin"],
  ["MUC", "Munich", "Munich", "DE", 48.3537, 11.775, "Europe/Berlin"],
  ["ZRH", "Zurich", "Zurich", "CH", 47.4582, 8.5555, "Europe/Zurich"],
  ["VIE", "Vienna", "Vienna", "AT", 48.1103, 16.5697, "Europe/Vienna"],
  ["MAD", "Barajas", "Madrid", "ES", 40.4983, -3.5676, "Europe/Madrid"],
  ["BCN", "El Prat", "Barcelona", "ES", 41.2974, 2.0833, "Europe/Madrid"],
  ["FCO", "Fiumicino", "Rome", "IT", 41.8003, 12.2389, "Europe/Rome"],
  ["ATH", "Athens", "Athens", "GR", 37.9364, 23.9445, "Europe/Athens"],
  ["CPH", "Copenhagen", "Copenhagen", "DK", 55.618, 12.656, "Europe/Copenhagen"],
  ["HEL", "Helsinki", "Helsinki", "FI", 60.3172, 24.9633, "Europe/Helsinki"],
  ["JNB", "O. R. Tambo", "Johannesburg", "ZA", -26.1392, 28.246, "Africa/Johannesburg"],
  ["CPT", "Cape Town", "Cape Town", "ZA", -33.9715, 18.6021, "Africa/Johannesburg"],
  ["ADD", "Bole", "Addis Ababa", "ET", 8.9779, 38.7993, "Africa/Addis_Ababa"],
  ["CAI", "Cairo", "Cairo", "EG", 30.1219, 31.4056, "Africa/Cairo"],
  ["LAX", "Los Angeles", "Los Angeles", "US", 33.9416, -118.4085, "America/Los_Angeles"],
  ["SFO", "San Francisco", "San Francisco", "US", 37.6213, -122.379, "America/Los_Angeles"],
  ["SEA", "Seattle–Tacoma", "Seattle", "US", 47.4502, -122.3088, "America/Los_Angeles"],
  ["LAS", "Harry Reid", "Las Vegas", "US", 36.084, -115.1537, "America/Los_Angeles"],
  ["HNL", "Daniel K. Inouye", "Honolulu", "US", 21.3245, -157.9251, "Pacific/Honolulu"],
  ["DEN", "Denver", "Denver", "US", 39.8561, -104.6737, "America/Denver"],
  ["DFW", "Dallas/Fort Worth", "Dallas", "US", 32.8998, -97.0403, "America/Chicago"],
  ["ORD", "O'Hare", "Chicago", "US", 41.9742, -87.9073, "America/Chicago"],
  ["ATL", "Hartsfield–Jackson", "Atlanta", "US", 33.6407, -84.4277, "America/New_York"],
  ["MIA", "Miami", "Miami", "US", 25.7959, -80.287, "America/New_York"],
  ["JFK", "John F. Kennedy", "New York", "US", 40.6413, -73.7781, "America/New_York"],
  ["EWR", "Newark", "Newark", "US", 40.6895, -74.1745, "America/New_York"],
  ["BOS", "Logan", "Boston", "US", 42.3656, -71.0096, "America/New_York"],
  ["IAD", "Dulles", "Washington", "US", 38.9531, -77.4565, "America/New_York"],
  ["YVR", "Vancouver", "Vancouver", "CA", 49.1967, -123.1815, "America/Vancouver"],
  ["YYZ", "Pearson", "Toronto", "CA", 43.6777, -79.6248, "America/Toronto"],
  ["MEX", "Benito Juárez", "Mexico City", "MX", 19.4361, -99.0719, "America/Mexico_City"],
  ["GRU", "Guarulhos", "São Paulo", "BR", -23.4356, -46.4731, "America/Sao_Paulo"],
  ["SCL", "Arturo Merino Benítez", "Santiago", "CL", -33.393, -70.7858, "America/Santiago"],
  ["EZE", "Ezeiza", "Buenos Aires", "AR", -34.8222, -58.5358, "America/Argentina/Buenos_Aires"],
];

export const AIRPORTS: Airport[] = RAW.map(([iata, name, city, country, lat, lon, tz]) => ({
  iata, name, city, country, lat, lon, tz,
}));

const byIata = new Map(AIRPORTS.map((a) => [a.iata, a]));
export const airportFor = (iata: string): Airport | undefined => byIata.get(iata.toUpperCase());

let loading: Promise<void> | null = null;
let worldwide: Airport[] = AIRPORTS;

/**
 * Adds every airport with an IATA code (public/airports.json, built from github.com/mwgg/Airports),
 * so real flights to anywhere have coordinates, a time zone and a country. Loaded once, when the app opens.
 */
export function loadAirports(): Promise<void> {
  loading ??= fetch(`${import.meta.env.BASE_URL}airports.json`)
    .then((r) => (r.ok ? r.json() : Promise.reject(new Error(String(r.status)))))
    .then((rows: [string, string, string, string, number, number, string, string][]) => {
      rows.forEach(([iata, , , , , , , icao]) => { const a = byIata.get(iata); if (a) a.icao = icao; });
      const more = rows.filter(([iata]) => !byIata.has(iata)).map(([iata, name, city, country, lat, lon, tz, icao]) => ({ iata, name, city, country, lat, lon, tz, icao }));
      more.forEach((a) => byIata.set(a.iata, a));
      worldwide = [...AIRPORTS, ...more];
    })
    .catch(() => { loading = null; });
  return loading;
}

/** Airports matching a code, city or name: the built-in major airports first. */
export function findAirports(query: string, max = 6): Airport[] {
  const s = query.toLowerCase();
  const code = s.length === 3 ? airportFor(s) : undefined;
  const rest = worldwide.filter((a) => a !== code && (a.iata.toLowerCase().startsWith(s) || a.city.toLowerCase().includes(s) || a.name.toLowerCase().includes(s)));
  return [...(code ? [code] : []), ...rest].slice(0, max);
}

export const REGIONS = ["Pacific", "Asia", "Europe", "Middle East", "North America", "Latin America", "Africa"];
const MIDDLE_EAST = new Set(["AE", "SA", "QA", "KW", "BH", "OM", "IR", "IQ", "IL", "JO", "LB", "SY", "YE", "PS"]);
const NORTH_AMERICA = new Set(["US", "CA", "PM", "GL", "BM"]);
/** The part of the world an airport is in, from its country and time zone. */
export function regionOf(iata: string): string | undefined {
  const a = airportFor(iata);
  if (!a) return undefined;
  if (MIDDLE_EAST.has(a.country)) return "Middle East";
  if (NORTH_AMERICA.has(a.country)) return "North America";
  return ({ Australia: "Pacific", Pacific: "Pacific", Asia: "Asia", Indian: "Asia", Europe: "Europe", Atlantic: "Europe", Africa: "Africa", America: "Latin America" } as Record<string, string>)[a.tz.split("/")[0]];
}
