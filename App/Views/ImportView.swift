import SwiftUI
import PhotosUI
import VisionKit
import AVFoundation
import UniformTypeIdentifiers

/// Import Flights: a boarding pass (camera, photo or PDF), a file from another app, or the phone's calendars.
/// Everything is read on this iPhone.
struct ImportSheet: View {
    @EnvironmentObject private var store: FlightStore
    @Environment(\.dismiss) private var dismiss
    /// Opens a flight that was added or updated.
    var open: ((String) -> Void)?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Boarding Pass").font(.title3.weight(.semibold))
                        BoardingPassImport { id in dismiss(); open?(id) }
                    }
                    .detailCard()
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Flight History").font(.title3.weight(.semibold)).foregroundStyle(Color.primary)
                        ImportExportRows(export: false)
                    }
                    .font(.subheadline).foregroundStyle(Color.secondary)
                    .detailCard()
                }
                .padding(18)
            }
            .navigationTitle("Import Flights").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
    }
}

/// Scan, photo and file buttons, then the flights found on the pass.
struct BoardingPassImport: View {
    @EnvironmentObject private var store: FlightStore
    let added: (String) -> Void
    @State private var scanning = false
    @State private var photo: PhotosPickerItem?
    @State private var picking = false
    @State private var legs: [PassLeg] = []
    @State private var busy = false
    @State private var message: String?
    @State private var manual: PassLeg?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("The barcode holds the flight, date, seat and booking code. Reading it works offline.").font(.subheadline).foregroundStyle(Color.secondary)
            if DataScannerViewController.isSupported || ScreenshotMode.isOn {
                Button { Task { await scan() } } label: { Label("Scan with Camera", systemImage: "barcode.viewfinder") }
            }
            PhotosPicker(selection: $photo, matching: .images) { Label("Choose Photo or Screenshot", systemImage: "photo") }
            Button { picking = true } label: { Label("Choose PDF or Image File", systemImage: "doc") }
            if busy { ProgressView() }
            if let message { Text(message).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary) }
            ForEach(legs) { leg in
                Divider()
                row(leg)
            }
        }
        .buttonStyle(.plain).foregroundStyle(.blue)
        .fullScreenCover(isPresented: $scanning) {
            ScannerView { text in
                let found = BoardingPass.parse(text)
                guard !found.isEmpty else { return false }
                scanning = false
                show(found)
                return true
            }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { await read(item) }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf, .image]) { result in
            guard case .success(let url) = result else { return }
            Task { await read(url) }
        }
        .sheet(item: $manual) { leg in
            ManualFlightView(prefill: leg.airline + leg.number, route: (leg.from, leg.to), date: Self.day(leg), pass: leg) { added($0) }.environmentObject(store)
        }
        .onAppear {
            // Screenshot mode: a made-up pass read by the real code.
            if UserDefaults.standard.string(forKey: "screen") == "import" {
                let day = Calendar.current.ordinality(of: .day, in: .year, for: .now) ?? 1
                show(BoardingPass.parse("M1TEST/PASSENGER      EABC123 SYDPVGMU 0736 " + String(format: "%03d", day) + "Y034A0025 100"))
            }
        }
    }

    private func read(_ item: PhotosPickerItem) async {
        busy = true
        defer { busy = false; photo = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { message = "Couldn't read this photo"; return }
        show(await BoardingPass.read(image))
    }

    private func read(_ url: URL) async {
        busy = true
        defer { busy = false }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { message = "Couldn't read this file"; return }
        if let image = UIImage(data: data) { show(await BoardingPass.read(image)) } else { show(await BoardingPass.read(pdf: data)) }
    }

    /// The pass's day on this phone's calendar.
    private static func day(_ leg: PassLeg) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: leg.day + " 12:00") ?? .now
    }

    private func saved(_ leg: PassLeg) -> Flight? {
        store.flights.first { $0.compactCode == leg.airline + leg.number && $0.dep.iata == leg.from && Fmt.localDay($0.depSched, $0.dep.timeZone) == leg.day }
    }

    private func details(_ leg: PassLeg) -> String {
        [Fmt.date(Self.day(leg), .current, "EEE d MMM yyyy"), leg.seat.map { "Seat \($0)" }, leg.booking].compactMap { $0 }.joined(separator: " • ")
    }

    private func row(_ leg: PassLeg) -> some View {
        let here = saved(leg)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                AirlineBadge(code: leg.airline, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(leg.airline) \(leg.number)  \(leg.from) → \(leg.to)").font(.body.weight(.semibold)).foregroundStyle(Color.primary)
                    Text(details(leg)).font(.subheadline).foregroundStyle(Color.secondary)
                }
            }
            Button { Task { await add(leg) } } label: {
                Text(busy ? "Adding…" : here == nil ? "Add Flight" : "Save Seat and Booking Code").font(.callout.weight(.semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 46).background(Color.blue, in: .capsule)
            }
            .disabled(busy)
        }
    }

    private func show(_ found: [PassLeg]) {
        legs = found
        message = found.isEmpty ? "No boarding pass barcode found. Try a sharper picture with the whole code in it." : nil
    }

    private func scan() async {
        message = nil
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined { _ = await AVCaptureDevice.requestAccess(for: .video) }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized, DataScannerViewController.isAvailable else {
            message = "Allow the camera for Window Seat in iOS Settings, or choose a photo."
            return
        }
        scanning = true
    }

    /// Fills in a saved flight, else looks the flight up, else asks for the times (a pass doesn't hold them).
    private func add(_ leg: PassLeg) async {
        if let f = saved(leg) {
            store.update(f.id) { $0.apply(leg) }
            added(f.id)
            return
        }
        busy = true
        defer { busy = false }
        var found: [Flight] = []
        if FlightService.isLive { found = (try? await FlightService.search(airline: leg.airline, number: leg.number, date: leg.day)) ?? [] }
        if var f = found.first(where: { $0.dep.iata == leg.from && $0.arr.iata == leg.to }) {
            f.apply(leg)
            added(store.add(f))
        } else {
            manual = leg
        }
    }
}

extension Flight {
    /// Seat, booking code and class from a boarding pass.
    mutating func apply(_ leg: PassLeg) {
        seat = leg.seat ?? seat
        booking = leg.booking ?? booking
        cabin = leg.cabin ?? cabin
    }
}

/// Full-screen camera that looks for barcodes. `found` returns true when the code was a boarding pass.
private struct ScannerView: View {
    let found: (String) -> Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Scanner(found: found)
            .ignoresSafeArea()
            .overlay(alignment: .topLeading) {
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).frame(width: 34, height: 34) }
                    .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Close")
                    .padding(18)
            }
            .overlay(alignment: .bottom) {
                Text("Point the camera at the barcode on your boarding pass").font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10).glassEffect(.regular, in: .capsule).padding(.bottom, 30)
            }
    }
}

private struct Scanner: UIViewControllerRepresentable {
    let found: (String) -> Bool
    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let c = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.pdf417, .aztec, .qr, .dataMatrix])], qualityLevel: .balanced, isHighlightingEnabled: true)
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ c: DataScannerViewController, context: Context) { if !c.isScanning { try? c.startScanning() } }
    static func dismantleUIViewController(_ c: DataScannerViewController, coordinator: Coordinator) { c.stopScanning() }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Bool
        private var done = false
        init(found: @escaping (String) -> Bool) { self.found = found }
        func dataScanner(_ s: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) { check(items) }
        func dataScanner(_ s: DataScannerViewController, didUpdate items: [RecognizedItem], allItems: [RecognizedItem]) { check(items) }
        private func check(_ items: [RecognizedItem]) {
            for case .barcode(let b) in items where !done {
                if let text = b.payloadStringValue, found(text) { done = true }
            }
        }
    }
}
