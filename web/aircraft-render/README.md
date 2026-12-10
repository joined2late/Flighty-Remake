# Aircraft renders

How the images in `web/public/aircraft` were made. Only needed to render them again.

1. Make a working folder with `planes/models/*.glb` (Flightradar24/fr24-3d-models), `planes/paint`, `planes/neo` and `planes/atr`
   (paint kits and AC3D files, see `web/public/aircraft/LICENSE.md`), `render/` (this folder, `render.js` named `r.js`, plus
   `npm i three@0.160`) and `out/`.
2. From `planes/`, run `paint-white.py`, `paint-white2.py` and `paint-fix5.py` to make the blank paint. `paint-fix5.py` also
   patches `r.js`; those patches are already in `render.js`, so skip that half.
3. Run `python render/serve.py .`, open http://127.0.0.1:5191/render/index.html and call `exportAll(Object.keys(LEN))` in the console.
   Images land in `out/` as `x-<key>.webp` and `x-<key>-fin.webp`.
4. Copy them to `web/public/aircraft` without the `x-`, and update the sizes in `web/src/aircraft/models.json`.

## Fitting paint to other types
`flat()` and `skin()` in render.js write flat paint maps and masks. `paint-transfer.py` fits them to another type, `paint-hand.py` draws the airlines that had no paint, and `paint-batch.py` makes everything in the fleet list (`fleets.py`) that is missing. Fleets are a working list, not an official source.
