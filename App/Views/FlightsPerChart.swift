import SwiftUI
import Charts

/// "Flights per" chart for the Passport: by year, month or weekday.
struct FlightsPerChart: View {
    enum By: String, CaseIterable, Identifiable {
        case year = "Year", month = "Month", weekday = "Weekday"
        var id: String { rawValue }
    }

    let past: [Flight]
    @State private var by: By = .month

    private var buckets: [(label: String, count: Int)] {
        let cal = Calendar.current
        switch by {
        case .year:
            let years = Dictionary(grouping: past) { cal.component(.year, from: $0.depSched) }
            return years.keys.sorted().map { (String($0), years[$0]!.count) }
        case .month:
            let names = cal.shortMonthSymbols
            let months = Dictionary(grouping: past) { cal.component(.month, from: $0.depSched) }
            return (1...12).map { (names[$0 - 1], months[$0]?.count ?? 0) }
        case .weekday:
            let names = cal.shortWeekdaySymbols
            let days = Dictionary(grouping: past) { cal.component(.weekday, from: $0.depSched) }
            // Start the week on the user's first weekday.
            return (0..<7).map { i in
                let d = (cal.firstWeekday - 1 + i) % 7 + 1
                return (names[d - 1], days[d]?.count ?? 0)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Flights per").font(.headline)
                Spacer()
                Picker("Flights per", selection: $by) {
                    ForEach(By.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 230)
            }
            Chart(buckets, id: \.label) { b in
                BarMark(x: .value(by.rawValue, b.label), y: .value("Flights", b.count))
                    .foregroundStyle(.purple.gradient)
                    .cornerRadius(4)
            }
            .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
            .frame(height: 150)
        }
        .glassCard()
    }
}
