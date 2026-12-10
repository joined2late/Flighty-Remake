import Foundation
import Vision
import UIKit
import PDFKit

/// A flight read from a boarding pass barcode (the IATA BCBP text inside the PDF417, Aztec or QR code). Read on this iPhone.
struct PassLeg: Hashable, Identifiable {
    var airline: String
    var number: String
    var from: String
    var to: String
    /// Departure day, "yyyy-MM-dd".
    var day: String
    var seat: String?
    var booking: String?
    var cabin: String?
    var id: String { "\(airline)\(number)-\(day)-\(from)" }
}

enum BoardingPass {
    /// Reads the text of a boarding pass barcode. Returns nothing when it isn't one.
    static func parse(_ text: String, now: Date = .now) -> [PassLeg] {
        let c = Array(text)
        guard c.count >= 58, c[0] == "M" || c[0] == "S", let legs = c[1].wholeNumberValue, (1...4).contains(legs) else { return [] }
        func field(_ at: Int, _ n: Int) -> String { at + n <= c.count ? String(c[at..<(at + n)]).trimmingCharacters(in: .whitespaces) : "" }

        // Date the pass was issued, when the airline filled it in: last digit of the year and the day of the year.
        var issued: (digit: Int, day: Int)?
        if c.count > 72, c[60] == ">" {
            let s = field(67, 4)
            if s.count == 4, let digit = Int(s.prefix(1)), let day = Int(s.suffix(3)), day > 0 { issued = (digit, day) }
        }

        var out: [PassLeg] = [], at = 23
        for _ in 0..<legs {
            guard at + 37 <= c.count else { break }
            let booking = field(at, 7), from = field(at + 7, 3), to = field(at + 10, 3), carrier = field(at + 13, 3)
            let raw = field(at + 16, 5), compartment = field(at + 24, 1), seatText = field(at + 25, 4)
            let number = String(raw.drop { $0 == "0" })
            guard let day = Int(field(at + 21, 3)), (1...366).contains(day), from.count == 3, to.count == 3, from.allSatisfy(\.isLetter), to.allSatisfy(\.isLetter),
                  !number.isEmpty, number.first?.isNumber == true, carrier.count >= 2 else { break }
            let seat = String(seatText.drop { $0 == "0" })
            out.append(PassLeg(airline: Airlines.find(carrier).iata, number: number, from: from.uppercased(), to: to.uppercased(), day: date(day, issued: issued, now: now),
                               seat: seat.first?.isNumber == true && seat.last?.isLetter == true ? seat : nil,
                               booking: booking.nilIfEmpty, cabin: cabin(compartment)))
            at += 37 + (Int(field(at + 35, 2), radix: 16) ?? 0)
        }
        return out
    }

    /// A pass only holds the day of the year. The year is the one closest to today, or the first after the pass was issued.
    private static func date(_ day: Int, issued: (digit: Int, day: Int)?, now: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let this = cal.component(.year, from: now)
        var year: Int
        if let issued {
            year = this
            while year % 10 != issued.digit { year -= 1 }
            if day < issued.day { year += 1 }
        } else {
            year = [this - 1, this, this + 1].min { abs(moment($0, day, cal).timeIntervalSince(now)) < abs(moment($1, day, cal).timeIntervalSince(now)) } ?? this
        }
        return Fmt.date(moment(year, day, cal), cal.timeZone, "yyyy-MM-dd")
    }

    private static func moment(_ year: Int, _ day: Int, _ cal: Calendar) -> Date {
        cal.date(byAdding: .day, value: day - 1, to: cal.date(from: DateComponents(year: year, month: 1, day: 1, hour: 12))!)!
    }

    /// Only the booking classes that mean the same at every airline; the others are left for the user.
    private static func cabin(_ c: String) -> String? {
        switch c {
        case "F": "First Class"
        case "J", "C": "Business"
        case "W": "Premium Economy"
        case "Y": "Economy"
        default: nil
        }
    }

    // MARK: Pictures and PDFs

    static func read(_ image: UIImage) async -> [PassLeg] {
        guard let cg = image.cgImage else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let request = VNDetectBarcodesRequest()
            request.symbologies = [.pdf417, .aztec, .qr, .dataMatrix]
            try? VNImageRequestHandler(cgImage: cg).perform([request])
            return (request.results ?? []).lazy.compactMap(\.payloadStringValue).map { parse($0) }.first { !$0.isEmpty } ?? []
        }.value
    }

    /// A boarding pass PDF: every page is drawn and searched for a barcode.
    static func read(pdf data: Data) async -> [PassLeg] {
        guard let doc = PDFDocument(data: data) else { return [] }
        var out: [PassLeg] = []
        for i in 0..<min(doc.pageCount, 8) {
            guard let page = doc.page(at: i) else { continue }
            let box = page.bounds(for: .mediaBox)
            let found = await read(page.thumbnail(of: CGSize(width: box.width * 3, height: box.height * 3), for: .mediaBox))
            for leg in found where !out.contains(where: { $0.id == leg.id }) { out.append(leg) }
        }
        return out
    }
}
