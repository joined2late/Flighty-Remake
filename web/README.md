# Window Seat

A flight tracker you can install on your iPhone's home screen. It runs from your PC, and your phone opens it over Wi-Fi.

## Run it

```powershell
cd C:\Users\andre\window-seat
npm run dev
```

Vite prints a **Network** address such as `http://192.168.1.20:5173`. On your iPhone (same Wi-Fi), open that address in Safari, tap **Share → Add to Home Screen**. Window Seat then opens full screen with its own icon.

The first time, Windows may ask whether Node.js can use the network: allow it on **Private networks**.

## Demo vs Live data

Settings (the gear on My Flights) switches between:

- **Demo**: any flight number gives a realistic flight on a real route. Flights board, take off and land as the clock moves. No keys needed.
- **Live**: real schedules, gates, delays and aircraft from AeroDataBox, plus live plane positions from OpenSky.

### Turning on Live data

1. Create a free RapidAPI account and subscribe to the **Basic (free)** plan of AeroDataBox:
   https://rapidapi.com/aedbx-aedbx/api/aerodatabox
2. Copy `.env.example` to `.env` and paste your key into `AERODATABOX_KEY=`.
3. Optional: create a free OpenSky account, add an API client under Account, and put its id and secret in `.env`. Without it OpenSky still works anonymously with lower limits.
4. Restart `npm run dev`, open Settings, choose **Live**.

Your keys stay in `.env` on the PC. The phone talks to the small relay built into `vite.config.ts` (`/api/adb`, `/api/opensky`), which adds the keys before forwarding requests. The free AeroDataBox tier has a monthly request limit, so live flights refresh every 2 minutes while in the air and every 10 minutes otherwise, and only within a day of departure.

## Apple Maps

The map in the app is a free vector map (OpenFreeMap). On a flight's detail screen, the **Maps** section opens the departure airport, arrival airport and the plane's current position in the Apple Maps app.

## Project layout

- `src/data`: airlines (badge colours) and airports
- `src/lib`: flight logic, demo engine, live API, storage
- `src/components`: map, bottom sheet, flight row, airline badge, icons
- `src/views`: My Flights, Flight Detail, Add Flight, Friends, History, Settings

Your flights are stored on the phone (browser local storage).
