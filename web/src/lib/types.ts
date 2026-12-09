export interface Place {
  iata: string;
  name: string;
  city: string;
  lat: number;
  lon: number;
  tz: string;
}

export type FlightStatus =
  | "scheduled"
  | "checkin"
  | "boarding"
  | "gateclosed"
  | "departed"
  | "enroute"
  | "approaching"
  | "landed"
  | "arrived"
  | "cancelled"
  | "diverted"
  | "unknown";

export interface LivePosition {
  lat: number;
  lon: number;
  altitudeFt?: number;
  speedKt?: number;
  track?: number;
  at: number;
  source: "aerodatabox" | "aviationstack" | "estimate";
}

/** Where a flight came from. "demo" is sample data; "manual" was typed in and never updates. */
export type FlightSource = "demo" | "manual" | "aerodatabox" | "aviationstack";

export interface Flight {
  id: string;
  airline: string; // IATA code
  number: string; // "11"
  dep: Place;
  arr: Place;
  /** All times are epoch milliseconds (UTC). */
  depSched: number;
  depEst?: number;
  depActual?: number;
  arrSched: number;
  arrEst?: number;
  arrActual?: number;
  depTerminal?: string;
  depGate?: string;
  arrTerminal?: string;
  arrGate?: string;
  baggage?: string;
  aircraftModel?: string;
  aircraftReg?: string;
  icao24?: string;
  apiStatus?: FlightStatus;
  live?: LivePosition;
  distanceKm?: number;
  seat?: string;
  booking?: string;
  /** Seat position chosen in Booking Details (window, aisle, …). */
  seatType?: string;
  cabin?: string;
  reason?: string;
  notes?: string;
  notify?: boolean;
  shared?: boolean;
  liveActivity?: boolean;
  source: FlightSource;
  updatedAt: number;
  /** Last refresh attempt that found nothing new. */
  checkedAt?: number;
}

export interface Friend {
  id: string;
  name: string;
  color: string;
  flight?: Flight;
}

export interface Settings {
  units: "km" | "mi";
  theme: "system" | "light" | "dark";
  developer?: boolean;
}

export interface AppState {
  flights: Flight[];
  friends: Friend[];
  settings: Settings;
  version: number;
}
