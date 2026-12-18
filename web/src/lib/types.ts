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
  source: "aerodatabox" | "airlabs" | "aviationstack" | "estimate";
}

/** One line in a flight's Updates list. */
export interface FlightUpdate { at: number; text: string; tone: "green" | "orange" | "red" | "blue" }

/** Where a flight came from. "demo" is sample data; "manual" was typed in and never updates. */
export type FlightSource = "demo" | "manual" | "aerodatabox" | "airlabs" | "aviationstack";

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
  updates?: FlightUpdate[];
  /** Time to Leave plan: minutes to be at the airport before departure, and the drive in minutes. */
  leave?: { buffer: number; drive: number };
  /** Real take-off and landing times, once known. Gate times are depActual and arrActual. */
  takeOff?: number;
  landing?: number;
  /** The provider's own forecast of the gate times, when it has one. */
  depPredicted?: number;
  arrPredicted?: number;
  /** Put away by the user: off the home list, still in the flight log. */
  archived?: boolean;
  /** Last refresh attempt that found nothing new. */
  checkedAt?: number;
  /** Trip checklist items the user ticked. */
  checklist?: string[];
  /** The aircraft's previous flight into the departure airport, from the automatic check. */
  inbound?: import("./monitor").InboundLeg;
}

export interface Friend {
  id: string;
  name: string;
  color: string;
  flights: Flight[];
}

export interface Settings {
  units: "km" | "mi";
  theme: "system" | "light" | "dark";
  developer?: boolean;
  /** IATA codes of starred airports. */
  favourites?: string[];
  /** Shown to friends on shared links. */
  name?: string;
  /** Daily delay alerts for starred airports. */
  favAlerts?: boolean;
}

export interface AppState {
  flights: Flight[];
  friends: Friend[];
  settings: Settings;
  version: number;
}
