# Aircraft side views

These images are renders of 3D aircraft models published under the GNU General Public License, version 2
(https://www.gnu.org/licenses/old-licenses/gpl-2.0.html). The images are shared under the same licence.

- Models: [Flightradar24/fr24-3d-models](https://github.com/Flightradar24/fr24-3d-models), made from the aircraft of the
  [FlightGear](https://www.flightgear.org) project and [FGMEMBERS](https://github.com/FGMEMBERS).
- Airbus A319neo, A320neo and A321neo: [FGMEMBERS/A320neo](https://github.com/FGMEMBERS/A320neo).
- ATR 72: [FGMEMBERS/ATR-72-500](https://github.com/FGMEMBERS/ATR-72-500).
- Blank paint: the paint kits that come with the FGMEMBERS aircraft.

Changes made for Window Seat: repainted plain white, cabin and cockpit windows darkened, landing gear left out, length set to
the manufacturer's published figure, and a separate fin image (`*-fin.webp`) so the airline's colour can be applied.
The scripts are in `web/aircraft-render/`.

## Airline paint and variants
- `liveries/`: the same models with the airline paint textures from the FGMEMBERS aircraft (FlightGear, GPL-2.0). Types without their own paint use the same airline's paint from another type, fitted to their shape. The paint of Aer Lingus, AirAsia, Iberia, LATAM, Scoot, Southwest and WestJet was drawn for this project. Airline names and logos belong to the airlines and only identify who flies the plane.
- `b38m`, `b39m` (737 MAX 8 and 9): the 737-800 model with the A320neo's LEAP engine scaled to size and split winglets. `a35k` (A350-1000) and `b78j` (787-10): the A350-900 and 787-9 lengthened by whole window spaces.
