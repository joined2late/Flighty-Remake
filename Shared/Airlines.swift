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
        ("D7", "XAX", "AirAsia X", "#C8102E", nil), ("3K", "JSA", "Jetstar Asia", "#FF5A00", nil),
        ("GK", "JJP", "Jetstar Japan", "#FF5A00", nil), ("HO", "DKH", "Juneyao Air", "#8E1B3A", nil),
        ("HU", "CHH", "Hainan Airlines", "#C8102E", nil), ("3U", "CSC", "Sichuan Airlines", "#C8102E", nil),
        ("MF", "CXA", "XiamenAir", "#00529B", nil), ("ZH", "CSZ", "Shenzhen Airlines", "#A6192E", nil),
        ("9C", "CQH", "Spring Airlines", "#00934B", nil), ("FM", "CSH", "Shanghai Airlines", "#B5121B", nil),
        ("SC", "CDG", "Shandong Airlines", "#C8102E", nil), ("GS", "GCR", "Tianjin Airlines", "#C8102E", nil),
        ("JD", "CBJ", "Capital Airlines", "#C8102E", nil), ("HX", "CRK", "Hong Kong Airlines", "#C8102E", nil),
        ("UO", "HKE", "HK Express", "#6A2C91", nil), ("JX", "SJX", "Starlux", "#8C6A3F", nil),
        ("IT", "TTW", "Tigerair Taiwan", "#F58220", nil), ("NX", "AMU", "Air Macau", "#C8102E", nil),
        ("VJ", "VJC", "VietJet Air", "#E31B23", nil), ("QH", "BAV", "Bamboo Airways", "#1F6F43", nil),
        ("PG", "BKP", "Bangkok Airways", "#0066B3", nil), ("FD", "AIQ", "Thai AirAsia", "#E4002B", nil),
        ("SL", "TLM", "Thai Lion Air", "#B5121B", nil), ("VZ", "TVJ", "Thai VietJet", "#E31B23", nil),
        ("QZ", "AWQ", "Indonesia AirAsia", "#E4002B", nil), ("JT", "LNI", "Lion Air", "#E31B23", nil),
        ("ID", "BTK", "Batik Air", "#8C1D40", nil), ("OD", "MXD", "Batik Air Malaysia", "#8C1D40", nil),
        ("QG", "CTV", "Citilink", "#3DAE2B", nil), ("5J", "CEB", "Cebu Pacific", "#F7B500", "#000000"),
        ("Z2", "APG", "Philippines AirAsia", "#E4002B", nil), ("BI", "RBA", "Royal Brunei", "#F2C400", "#000000"),
        ("UL", "ALK", "SriLankan Airlines", "#0B4EA2", nil), ("MM", "APJ", "Peach", "#C6007E", nil),
        ("7C", "JJA", "Jeju Air", "#FF6A00", nil), ("LJ", "JNA", "Jin Air", "#6CB33F", nil),
        ("TW", "TWB", "T'way Air", "#D7282F", nil), ("BX", "ABL", "Air Busan", "#0067B1", nil),
        ("IX", "AXB", "Air India Express", "#E4002B", nil), ("SG", "SEJ", "SpiceJet", "#E31B23", nil),
        ("QP", "AKJ", "Akasa Air", "#FF6900", nil), ("UK", "VTI", "Vistara", "#4B2D73", nil),
        ("BG", "BBC", "Biman Bangladesh", "#006A4E", nil), ("PK", "PIA", "Pakistan International", "#00573F", nil),
        ("FZ", "FDB", "flydubai", "#F26B21", nil), ("G9", "ABY", "Air Arabia", "#C8102E", nil),
        ("WY", "OMA", "Oman Air", "#B2955D", nil), ("GF", "GFA", "Gulf Air", "#A67C00", nil),
        ("KU", "KAC", "Kuwait Airways", "#0067B1", nil), ("RJ", "RJA", "Royal Jordanian", "#1E1E1E", nil),
        ("ME", "MEA", "Middle East Airlines", "#00693C", nil), ("LY", "ELY", "El Al", "#0033A0", nil),
        ("XY", "KNE", "flynas", "#00A19A", nil), ("PC", "PGT", "Pegasus", "#F9B000", "#000000"),
        ("SU", "AFL", "Aeroflot", "#00256A", nil), ("TP", "TAP", "TAP Air Portugal", "#00A14B", nil),
        ("AZ", "ITY", "ITA Airways", "#003B7A", nil), ("LO", "LOT", "LOT Polish Airlines", "#11397E", nil),
        ("SN", "BEL", "Brussels Airlines", "#003A70", nil), ("EW", "EWG", "Eurowings", "#8E1D5B", nil),
        ("4Y", "OCN", "Discover Airlines", "#0A2240", nil), ("W6", "WZZ", "Wizz Air", "#C6007E", nil),
        ("VY", "VLG", "Vueling", "#F2C400", "#000000"), ("UX", "AEA", "Air Europa", "#005AA9", nil),
        ("TO", "TVF", "Transavia France", "#00A651", nil), ("HV", "TRA", "Transavia", "#00A651", nil),
        ("DY", "NOZ", "Norwegian", "#D81939", nil), ("A3", "AEE", "Aegean", "#00376E", nil),
        ("OK", "CSA", "Czech Airlines", "#00529B", nil), ("RO", "ROT", "TAROM", "#003B7A", nil),
        ("JU", "ASL", "Air Serbia", "#0C2340", nil), ("OU", "CTN", "Croatia Airlines", "#003B7A", nil),
        ("FI", "ICE", "Icelandair", "#003A70", nil), ("LS", "EXS", "Jet2", "#E4002B", nil),
        ("BY", "TOM", "TUI Airways", "#70CBF4", "#000000"), ("AT", "RAM", "Royal Air Maroc", "#C8102E", nil),
        ("TU", "TAR", "Tunisair", "#E2001A", nil), ("KQ", "KQA", "Kenya Airways", "#C8102E", nil),
        ("WB", "RWD", "RwandAir", "#00529B", nil), ("NF", "AVN", "Air Vanuatu", "#F2A900", nil),
        ("PX", "ANG", "Air Niugini", "#C8102E", nil), ("SB", "ACI", "Aircalin", "#00529B", nil),
        ("TN", "THT", "Air Tahiti Nui", "#0091B3", nil), ("IE", "SOL", "Solomon Airlines", "#00529B", nil),
        ("F9", "FFT", "Frontier", "#00643E", nil), ("NK", "NKS", "Spirit", "#FFEC00", "#000000"),
        ("G4", "AAY", "Allegiant", "#00529B", nil), ("SY", "SCX", "Sun Country", "#F26B21", nil),
        ("TS", "TSC", "Air Transat", "#00A3E0", nil), ("PD", "POE", "Porter", "#0B2343", nil),
        ("Y4", "VOI", "Volaris", "#A3238E", nil), ("VB", "VIV", "Viva", "#78BE20", nil),
        ("CM", "CMP", "Copa Airlines", "#0060A9", nil), ("AV", "AVA", "Avianca", "#E4002B", nil),
        ("G3", "GLO", "Gol", "#FF6A00", nil), ("AD", "AZU", "Azul", "#0B2D6B", nil),
        ("AR", "ARG", "Aerolíneas Argentinas", "#00A1DE", nil),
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
