# Window Seat

A flight tracker you can install on your iPhone's home screen. It runs from your PC, and your phone opens it over Wi-Fi.

## Run it

```powershell
cd C:\Users\andre\Flighty-Remake\web
npm run dev
```

Vite prints a **Network** address such as `http://192.168.1.20:5173`. On your iPhone (same Wi-Fi), open that address in Safari, tap **Share → Add to Home Screen**. Window Seat then opens full screen with its own icon.

The first time, Windows may ask whether Node.js can use the network: allow it on **Private networks**.

## Flight data

Searches return real flights, using your own free key. Open Settings (tap the avatar), turn on **Developer Mode** and paste a key:

| Source | Free plan | What it gives |
|---|---|---|
| [AeroDataBox](https://rapidapi.com/aedbx-aedbx/api/aerodatabox) (RapidAPI, Basic plan) | 400 units a month, 2 per lookup | Any date, gates, delays, aircraft, Find by Route (4 units), inbound plane |
| [AviationStack](https://aviationstack.com/signup/free) | 100 calls a month | Today's flights only |

With both keys, AeroDataBox is used. With no key, search still shows a flight number's real route (adsb.lol community data, no times), and you can add the times yourself.

Keys stay in this browser's local storage and are sent only to their own provider. They are never in this repo. The page counts usage and stops before a limit; real flights within a day of departure refresh on their own while the page is open.

**Load Sample Flights** in Settings adds made-up flights for looking around. They never use a key.

## Apple Maps

The map in the app is a free vector map (OpenFreeMap). On a flight's detail screen, the **Maps** section opens the departure airport, arrival airport and the plane's current position in the Apple Maps app.

## Project layout

- `src/data`: airlines (badge colours) and airports
- `src/lib`: flight logic, flight data APIs, sample flights, storage
- `src/components`: map, bottom sheet, flight row, airline badge, icons
- `src/views`: My Flights, Flight Detail, Add Flight, Friends, History, Settings

Your flights are stored on the phone (browser local storage).
