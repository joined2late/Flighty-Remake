import Foundation

struct Airline: Hashable {
    let iata: String
    let icao: String
    let name: String
    /// Badge background, hex.
    let color: String
    /// Badge text colour, hex.
    let text: String
}

/// Airline badge colours (approximate brand colours) with IATA codes. Matches the Figma Airline Badge set.
enum Airlines {
    static let all: [Airline] = raw.map { Airline(iata: $0.0, icao: $0.1, name: $0.2, color: $0.3, text: $0.4 ?? "#FFFFFF") }

    private static let raw: [(String, String, String, String, String?)] = [
        ("QF", "QFA", "Qantas", "#E0001B", nil), ("JQ", "JST", "Jetstar", "#FF5A00", nil),
        ("VA", "VOZ", "Virgin Australia", "#5B1F69", nil), ("ZL", "RXA", "Rex Airlines", "#0B2D5B", nil),
        ("NZ", "ANZ", "Air New Zealand", "#111111", nil), ("FJ", "FJI", "Fiji Airways", "#1B3E6F", nil),
        ("SQ", "SIA", "Singapore Airlines", "#1D2E5E", "#F2B230"), ("TR", "TGW", "Scoot", "#FFD200", "#000000"),
        ("CX", "CPA", "Cathay Pacific", "#006564", nil), ("EK", "UAE", "Emirates", "#D71921", nil),
        ("QR", "QTR", "Qatar Airways", "#5C0632", nil), ("EY", "ETD", "Etihad Airways", "#BD8B13", nil),
        ("TK", "THY", "Turkish Airlines", "#C8102E", nil), ("BA", "BAW", "British Airways", "#075AAA", nil),
        ("VS", "VIR", "Virgin Atlantic", "#DA0530", nil), ("AF", "AFR", "Air France", "#002157", nil),
        ("KL", "KLM", "KLM", "#00A1DE", nil), ("LH", "DLH", "Lufthansa", "#05164D", "#F9BA00"),
        ("LX", "SWR", "Swiss", "#E2001A", nil), ("OS", "AUA", "Austrian", "#E3001B", nil),
        ("IB", "IBE", "Iberia", "#D7192D", "#FFCC00"), ("AY", "FIN", "Finnair", "#0B1560", nil),
        ("SK", "SAS", "SAS", "#000B4F", nil), ("EI", "EIN", "Aer Lingus", "#006272", nil),
        ("FR", "RYR", "Ryanair", "#073590", "#F1C933"), ("U2", "EZY", "easyJet", "#FF6600", nil),
        ("AA", "AAL", "American Airlines", "#0078D2", nil), ("DL", "DAL", "Delta", "#003366", nil),
        ("UA", "UAL", "United", "#005DAA", nil), ("WN", "SWA", "Southwest", "#304CB2", "#FFBF27"),
        ("AS", "ASA", "Alaska Airlines", "#01426A", nil), ("B6", "JBU", "JetBlue", "#003876", nil),
        ("HA", "HAL", "Hawaiian Airlines", "#5A2A82", nil), ("AC", "ACA", "Air Canada", "#D22630", nil),
        ("WS", "WJA", "WestJet", "#00A0A8", nil), ("AM", "AMX", "Aeroméxico", "#0B2343", nil),
        ("LA", "LAN", "LATAM", "#1B0088", nil), ("NH", "ANA", "ANA", "#13448F", nil),
        ("JL", "JAL", "Japan Airlines", "#CC0000", nil), ("KE", "KAL", "Korean Air", "#00A1E4", nil),
        ("OZ", "AAR", "Asiana", "#7B6A58", nil), ("CI", "CAL", "China Airlines", "#9E2A55", nil),
        ("BR", "EVA", "EVA Air", "#00704A", nil), ("CA", "CCA", "Air China", "#C8102E", nil),
        ("MU", "CES", "China Eastern", "#00205B", nil), ("CZ", "CSN", "China Southern", "#0073B7", nil),
        ("TG", "THA", "Thai Airways", "#5C2D91", nil), ("MH", "MAS", "Malaysia Airlines", "#003B7A", nil),
        ("GA", "GIA", "Garuda Indonesia", "#00577C", nil), ("PR", "PAL", "Philippine Airlines", "#003893", nil),
        ("VN", "HVN", "Vietnam Airlines", "#005F6A", "#E8B33C"), ("AI", "AIC", "Air India", "#DA0E29", nil),
        ("6E", "IGO", "IndiGo", "#001B94", nil), ("SA", "SAA", "South African Airways", "#00205B", nil),
        ("ET", "ETH", "Ethiopian Airlines", "#0D7A3E", "#FCDD09"), ("MS", "MSR", "EgyptAir", "#002B5C", nil),
        ("SV", "SVA", "Saudia", "#006C35", nil), ("AK", "AXM", "AirAsia", "#FF0000", nil),
    ]

    private static let index: [String: Airline] = {
        var d: [String: Airline] = [:]
        for a in all { d[a.iata] = a; d[a.icao] = a }
        return d
    }()

    static func find(_ code: String) -> Airline {
        let c = code.uppercased()
        if let a = index[c] { return a }
        let hue = c.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 360 }
        return Airline(iata: String(c.prefix(2)), icao: c, name: c.isEmpty ? "Unknown airline" : c,
                       color: hslHex(Double(hue)), text: "#FFFFFF")
    }

    /// "QF11", "qf 11", "QFA11", "6E123" -> ("QF", "11")
    static func parseFlightNumber(_ input: String) -> (airline: String, number: String)? {
        let s = input.uppercased().replacingOccurrences(of: " ", with: "")
        guard let m = s.wholeMatch(of: #/([A-Z0-9]{2}[A-Z]?)(\d{1,4}[A-Z]?)/#) else { return nil }
        let code = String(m.1)
        if code.count == 2, code.allSatisfy(\.isNumber) { return nil }
        return (find(code).iata, String(m.2))
    }

    private static func hslHex(_ h: Double) -> String {
        let s = 0.45, l = 0.35
        let c = (1 - abs(2 * l - 1)) * s
        let x = c * (1 - abs((h / 60).truncatingRemainder(dividingBy: 2) - 1))
        let m = l - c / 2
        let (r, g, b): (Double, Double, Double) = switch h {
        case ..<60: (c, x, 0)
        case ..<120: (x, c, 0)
        case ..<180: (0, c, x)
        case ..<240: (0, x, c)
        case ..<300: (x, 0, c)
        default: (c, 0, x)
        }
        return String(format: "#%02X%02X%02X", Int((r + m) * 255), Int((g + m) * 255), Int((b + m) * 255))
    }
}
