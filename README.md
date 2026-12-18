# Window Seat

A personal flight tracker for iPhone (iOS 26), plus a website version. Apple Maps with a globe, live flight status, gates, terminals and baggage belts, Live Activities on the Lock Screen and in the Dynamic Island, Home and Lock Screen widgets, alerts, friends' flights, Passport stats and light and dark mode. It runs on free plans only and is not on the App Store.

- Website: https://joined2late.github.io/Flighty-Remake/
- Latest iPhone build: [Releases](https://github.com/joined2late/Flighty-Remake/releases/latest) (`WindowSeat.ipa`)
- SideStore / AltStore source: `https://github.com/joined2late/Flighty-Remake/releases/latest/download/source.json`

## Install on iPhone

You need an iPhone on iOS 26 and a free Apple ID. No Mac and no paid developer account.

### Option A: SideStore source (updates appear by themselves)

1. In SideStore open **Sources**, tap **+** and paste the source address above.
2. Open **Window Seat** in that source and tap **Get** (or **Free**).
3. New builds show up under **Updates**. Updating keeps your flights and doesn't use new App IDs.

AltStore can add the same source the same way.

### Option B: import the IPA directly

1. Download `WindowSeat.ipa` from the [latest release](https://github.com/joined2late/Flighty-Remake/releases/latest) (or from a build's **Artifacts** on the Actions tab).
2. Install it with one of these:
   - **SideStore**: **My Apps**, tap **+**, pick the IPA in Files.
   - **AltStore**: **My Apps**, tap **+**, pick the IPA.
   - **Sideloadly** (Windows or Mac): plug the iPhone in, drag the IPA in, enter your Apple ID, press **Start**. Leave **Remove app extensions** off, or the widgets and Live Activities are lost.
3. To update, install the newer IPA over the old one. Your flights stay.

### First time on the phone

- Settings → General → VPN & Device Management → trust your Apple ID (Sideloadly).
- Settings → Privacy & Security → Developer Mode → on, then restart, if iOS asks.
- Allow notifications when Window Seat asks, for alerts.

### Free Apple ID limits

- **7 days.** The signature lasts 7 days. Refresh Window Seat in SideStore or AltStore (or run Sideloadly again) before then, ideally on Wi-Fi the day before a trip. If it expires the app won't open until refreshed; your flights are kept.
- **3 apps.** At most 3 sideloaded apps at once (SideStore itself counts as one).
- **10 App IDs a week.** Window Seat uses 2 (the app and its widget extension). Updating uses none.
- **No push.** Apple's push service needs a paid account, so alerts and Live Activities update whenever the app or iOS's background refresh checks. Countdowns and progress bars move on their own.

The widgets read the app's data through an App Group. SideStore and AltStore rename the group when they sign the app, and the app and widgets find the new name by themselves. If widgets stay empty after installing with another tool, open the app once. Flights are also kept in the app's own folder, so nothing is lost either way.

## Flight data and keys

The app never makes up flights. Searching and live status need a free key, typed into the app by you: avatar → Settings → **Developer Mode** on → **API Keys**. Keys stay in the iPhone Keychain (website: that browser's storage) and are never in this repo.

| Space | Service | Free plan | Used for |
|---|---|---|---|
| Main | AeroDataBox on RapidAPI | 400 units a month | Flights on any date, gates, delays, aircraft, inbound plane, airport boards, delay history, aircraft ages |
| Backup 1 | AeroDataBox on API.Market | 400 units | The same, when the main one runs out |
| Backup 2 | AirLabs | about 1,000 calls a month | Current flights only |
| Backup 3 | AviationStack | 100 calls a month | Current flights only |

No key needed: adsb.fi and OpenSky (live positions, nearby planes), adsb.lol (a flight number's route), Open-Meteo (weather and forecasts), RainViewer (radar), OpenStreetMap (gate numbers), Apple Maps.

### What things cost (AeroDataBox units)

| What | Units | When |
|---|---|---|
| Flight lookup or refresh | 2 | Search, and refreshes that get closer together near departure |
| Airport board (departures, arrivals, delays) | 2 | Opening an airport, 2 to 4 hours before departure, favourite airport alerts; reused for 3 hours |
| Inbound plane | 2 | From 8 hours before departure |
| Delay history (Arrival Forecast) | 6 | Once per flight, kept 3 days |
| Aircraft age | 1 | Once per plane, kept for good |

A flight costs roughly 50 units from adding to landing (an estimate). The app counts every unit, keeps some back for searches and moves to the next space when one runs out. Extras (airport boards, forecasts, ages, favourite airport alerts) stop by themselves while fewer than 100 units are left, so your own flights keep updating.

## Features

- **My Flights**: countdowns, gate and baggage belt, terminal, status colours, the flight on the map with speed and altitude, nearby planes and gate numbers at major airports.
- **Flight page**: status, times, booking code and seat, Time to Leave, trip checklist, airport and weather cards, Connection Assistant, Delay Outlook, Arrival Forecast, Where's My Plane with the inbound plane and the aircraft's age, Detailed Timetable, airline card, route history, updates and notes.
- **Delay Outlook**: the likelihood of a delay (Low, Medium, High) from real signals only, each with its source: the airline's own delay, a late inbound plane, delays at the departure airport now, the flight's last 90 days, and the weather forecast at both airports. It never guesses minutes.
- **Alerts**: check-in, day-before check, schedule, terminal, gate and aircraft changes, delays, boarding, take-off, landing, belt, a late inbound plane, connections at risk, delays at the departure airport, and a daily delay check of your favourite airports (Settings → Alerts → Favourite Airports, off at first).
- **Friends**: their flights, each with their own alert level.
- **Passport**: all-time stats, Delay Report, Aircraft Stats with newest, oldest and median aircraft age, Year in Review, past flights log.
- **Import**: boarding pass (camera, photo or PDF), CSV (Flighty and myFlightradar24 exports), .ics, Calendar.
- **Widgets and Live Activities**: Next Flight (small, medium, Lock Screen), Upcoming Flights (large), Lock Screen and Dynamic Island.
- Works offline with what was last loaded.

### Not included

- An Apple Watch app.
- Instant alerts while the app is closed, live sharing through a server, importing flights from email (each needs a paid account or a server).
- Flighty's own delay and gate predictions, security queue times and air traffic control notices: no free data.

## How it is built

Every push to `main` that touches the app runs `.github/workflows/build.yml` on a free GitHub Mac:

1. Builds the app with Xcode 26 (XcodeGen makes the project from `project.yml`), version `1.0.<run number>`.
2. Signs it ad hoc with the App Group, checks the IPA (bundle IDs, versions, widget extension, entitlements) and publishes a GitHub Release `build-<n>` with `WindowSeat.ipa` and `source.json`.
3. Runs the app in an iPhone 16 Pro simulator and saves light and dark screenshots of every screen (the **screenshots** artifact).

Changes under `web/` publish the website instead (`.github/workflows/pages.yml`).

| Folder | What |
|---|---|
| `App/` | The app: screens, flight store, data services, alerts, Live Activity manager |
| `Widgets/` | Widget extension: widgets and Live Activity |
| `Shared/` | Models, flight maths, airlines, airports, shared storage, widget views (in both targets) |
| `web/` | The website (React and Vite); aircraft images, airports and gates shared with the app |

Aircraft images are rendered from FlightGear and Flightradar24 3D models (GPL-2.0, see `web/public/aircraft/LICENSE.md`). Gate numbers © OpenStreetMap contributors (ODbL). Flight data from the services above.
