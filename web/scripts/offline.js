import { createHash } from "node:crypto";
import { readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

/** Writes dist/sw.js with the list of files to keep on the device, so the website opens without a connection. */
export function offline() {
  let out = "dist";
  return {
    name: "offline",
    apply: "build",
    configResolved(c) { out = c.build.outDir; },
    closeBundle() {
      const files = readdirSync(out, { recursive: true, withFileTypes: true })
        .filter((f) => f.isFile()).map((f) => join(f.parentPath, f.name).slice(join(out).length + 1).replaceAll("\\", "/"))
        .filter((f) => f !== "sw.js" && !f.endsWith(".md")).sort();
      const hash = (f) => createHash("sha256").update(readFileSync(join(out, f))).digest("hex").slice(0, 10);
      const art = Object.fromEntries(files.filter((f) => f.startsWith("aircraft/")).map((f) => [f, hash(f)]));
      const app = files.filter((f) => !f.startsWith("aircraft/"));
      const template = readFileSync("scripts/sw.js", "utf8");
      const build = createHash("sha256").update(template + app.map((f) => f + hash(f)).join() + JSON.stringify(art)).digest("hex").slice(0, 10);
      writeFileSync(join(out, "sw.js"), template.replace("__BUILD__", build).replace("__APP__", JSON.stringify(app)).replace("__ART__", JSON.stringify(art)));
    },
  };
}
