import { airlineFor } from "../data/airlines";

/** A flight read from a boarding pass barcode (the IATA BCBP text). Nothing leaves this browser. */
export interface PassLeg { airline: string; number: string; from: string; to: string; day: string; seat?: string; booking?: string; cabin?: string }

const CABIN: Record<string, string> = { F: "First Class", J: "Business", C: "Business", W: "Premium Economy", Y: "Economy" };

/** Reads the text of a boarding pass barcode. Returns nothing when it isn't one. */
export function parsePass(text: string, now = Date.now()): PassLeg[] {
  if (text.length < 58 || !/^[MS][1-4]/.test(text)) return [];
  const field = (at: number, n: number) => text.slice(at, at + n).trim();
  // Date the pass was issued, when the airline filled it in: last digit of the year and the day of the year.
  const issue = text[60] === ">" ? field(67, 4).match(/^(\d)(\d{3})$/) : null;
  const moment = (year: number, day: number) => Date.UTC(year, 0, day, 12);
  const date = (day: number) => {
    const y = new Date(now).getUTCFullYear();
    let year: number;
    if (issue && +issue[2] > 0) {
      year = y;
      while (year % 10 !== +issue[1]) year--;
      if (day < +issue[2]) year++;
    } else year = [y - 1, y, y + 1].sort((a, b) => Math.abs(moment(a, day) - now) - Math.abs(moment(b, day) - now))[0];
    return new Date(moment(year, day)).toISOString().slice(0, 10);
  };
  const out: PassLeg[] = [];
  let at = 23;
  for (let i = 0; i < +text[1] && at + 37 <= text.length; i++) {
    const from = field(at + 7, 3).toUpperCase(), to = field(at + 10, 3).toUpperCase(), carrier = field(at + 13, 3);
    const number = field(at + 16, 5).replace(/^0+/, ""), day = +field(at + 21, 3), seat = field(at + 25, 4).replace(/^0+/, "");
    if (!/^[A-Z]{3}$/.test(from) || !/^[A-Z]{3}$/.test(to) || !/^\d/.test(number) || !(day >= 1 && day <= 366) || carrier.length < 2) break;
    out.push({ airline: airlineFor(carrier).iata, number, from, to, day: date(day), seat: /^\d+[A-Z]$/.test(seat) ? seat : undefined, booking: field(at, 7) || undefined, cabin: CABIN[field(at + 24, 1)] });
    at += 37 + (parseInt(field(at + 35, 2), 16) || 0);
  }
  return out;
}

/** Finds a boarding pass barcode in a photo or screenshot. The reader (about 1 MB) loads the first time it's needed. */
export async function readPass(file: File): Promise<PassLeg[]> {
  const [{ readBarcodes, prepareZXingModule }, wasm] = await Promise.all([import("zxing-wasm/reader"), import("zxing-wasm/reader/zxing_reader.wasm?url")]);
  prepareZXingModule({ overrides: { locateFile: (path: string, prefix: string) => (path.endsWith(".wasm") ? wasm.default : prefix + path) } });
  for (const code of await readBarcodes(file, { formats: ["PDF417", "Aztec", "QRCode", "DataMatrix"], tryHarder: true })) {
    const legs = parsePass(code.text);
    if (legs.length) return legs;
  }
  return [];
}
