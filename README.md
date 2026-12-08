# Window Seat (iOS)

A personal flight tracker for iPhone: Apple Maps, live flight status, Live Activities on the Lock Screen and Dynamic Island, Home and Lock Screen widgets, notifications, friends' flights, flying stats, and light/dark mode. Everything runs on free plans.

## How it gets onto your iPhone (no Mac, no paid Apple account)

1. **Push to `main`.** GitHub Actions builds the app on a free Mac runner (`.github/workflows/build.yml`) and uploads **WindowSeat-ipa** as an artifact. Open the repo's **Actions** tab, select the latest run and download it, then unzip it to get `WindowSeat.ipa`.
2. **Install with Sideloadly** (free, Windows): https://sideloadly.io
   - Plug in your iPhone, open Sideloadly, drag in `WindowSeat.ipa`, enter your Apple ID and press Start.
   - On the iPhone: Settings → General → VPN & Device Management → trust your Apple ID.
   - Turn on Developer Mode if asked: Settings → Privacy & Security → Developer Mode.
3. **Re-sign every 7 days.** Free Apple IDs sign apps for 7 days. Re-run Sideloadly (or turn on its automatic refresh) before then; your flights are kept.

## Flight data (all free)

Add keys in the app: My Flights → gear → Settings. Keys are stored in the iPhone Keychain, never in this repo.

| Source | Free plan | Used for |
|---|---|---|
| Demo | built in | Any flight number gives a realistic flight; no key needed. |
| AviationStack | 100 calls/month, HTTP only, current flights | Adding and refreshing flights. |
| AeroDataBox (RapidAPI, optional) | free Basic plan | Flights on any date with gates, delays, aircraft. |
| OpenSky (optional account) | free | Live plane positions while airborne. |

The app counts calls per month and stops automatic refreshes before a limit, keeping a few calls for manual refreshes. With AviationStack's 100 calls, automatic refreshes are spaced hours apart; live positions come from OpenSky, which doesn't use that budget.

## Live Activities, widgets and notifications

- **Live Activities** start 4 hours before departure. The countdown and progress bar animate on their own; the app updates gate and delay details whenever it refreshes (paid push updates aren't available on a free Apple ID).
- **Widgets:** Next Flight (small, medium, Lock Screen) and Upcoming Flights (large). They read data the app shares through an App Group.
- **Notifications:** reminders 3 hours before departure, at boarding and 30 minutes before landing, plus alerts when a refresh finds a gate, delay or status change.

## Project layout

- `project.yml`: XcodeGen spec (the build machine generates the Xcode project from it)
- `App/`: the app: views, flight store, API clients, Live Activity and notification managers
- `Widgets/`: widget extension: widgets and the Live Activity UI
- `Shared/`: models, flight logic, airlines and airports, shared storage (compiled into both)
