// PRISME · application — état global et cycle d'enregistrement
import SwiftUI
import AppKit
import AVFoundation
import ScreenCaptureKit

@MainActor
final class AppState: ObservableObject {

    static let defaultsKey = "prisme.settings"

    @Published var set = Settings()
    @Published var share = Shareables()
    @Published var target: CaptureTarget?
    @Published var recording = false {
        didSet {   // panneau flottant de contrôle — il n’est pas filmé (le filtre exclut notre PID)
            if recording { Controls.shared.show(self) } else { Controls.shared.hide() }
        }
    }
    @Published var elapsed = 0
    @Published var clips: [Clip] = []
    @Published var playing: Clip?
    @Published var status = ""
    @Published var error: String?
    @Published var granted = Engine.hasPermission
    @Published var counters = (frames: 0, audio: 0, dropped: 0, peak: Float(0))

    private let engine = Engine()
    private var ticker: Timer?
    private var startedAt = Date()

    init() {
        if let d = UserDefaults.standard.data(forKey: AppState.defaultsKey),
           let s = try? JSONDecoder().decode(Settings.self, from: d) { set = s }
        Task { await refresh(); await reload() }
    }

    func persist() {
        if let d = try? JSONEncoder().encode(set) { UserDefaults.standard.set(d, forKey: AppState.defaultsKey) }
    }

    // MARK: sources

    func refresh() async {
        share = await Engine.shareables()
        granted = Engine.hasPermission
        if target == nil { target = share.displays.isEmpty ? nil : .display(0) }
    }

    func ask() {
        _ = Engine.askPermission()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            Task { await self?.refresh() }
        }
    }

    func openPrivacy() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(u)
        }
    }

    // MARK: bibliothèque

    struct Clip: Identifiable, Hashable {
        let id = UUID()
        var url: URL
        var name: String { url.deletingPathExtension().lastPathComponent }
        var ext: String { url.pathExtension.uppercased() }
    }

    func reload() async {
        let dir = URL(fileURLWithPath: set.folder, isDirectory: true)
        let fm = FileManager.default
        let keep: Set<String> = ["mp4", "mov", "m4v"]
        let found = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { keep.contains($0.pathExtension.lowercased()) }
        let dated = found.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        clips = dated.sorted { $0.1 > $1.1 }.map { Clip(url: $0.0) }
    }

    func reveal(_ c: Clip) { NSWorkspace.shared.activateFileViewerSelecting([c.url]) }
    func openExternal(_ c: Clip) { NSWorkspace.shared.open(c.url) }

    func pickFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false
        p.allowsMultipleSelection = false
        p.directoryURL = URL(fileURLWithPath: set.folder, isDirectory: true)
        p.prompt = "Choisir"
        p.title = "Dossier d’enregistrement"
        if p.runModal() == .OK, let u = p.url {
            set.folder = u.path; persist()
            Task { await reload() }
        }
    }

    // MARK: enregistrer

    func toggleRecord() {
        recording ? stop() : start()
    }

    func start() {
        error = nil
        guard granted else { ask(); return }
        guard let t = target else { status = "Choisis une source."; return }
        status = "…"; recording = true
        let snap = set
        Task {
            await refresh()
            do {
                let url = try await engine.start(target: t, set: snap, content: share)
                startedAt = Date()
                status = "dans " + snap.folder
                ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
                    Task { @MainActor in
                        self.elapsed = Int(Date().timeIntervalSince(self.startedAt))
                        self.counters = self.engine.counters
                    }
                }
                _ = url
            } catch {
                await MainActor.run { self.recording = false; self.elapsed = 0; self.status = ""; self.error = error.localizedDescription }
            }
        }
    }

    func stop() {
        ticker?.invalidate(); ticker = nil
        status = "écriture…"
        Task {
            do {
                _ = try await engine.stop()
                await reload()
                status = ""
            } catch {
                status = ""; error2(error.localizedDescription)
            }
            elapsed = 0
            recording = false
            counters = engine.counters
        }
    }

    private func error2(_ m: String) { error = m }

    var elapsedText: String {
        String(format: "%02d:%02d", elapsed / 60, elapsed % 60)
    }

    var estimatePerMin: String { "\(Double(set.mbps) * 7.5) Mo/min" }

    // MARK: coupe

    /// Exporte la partie [a,b] du clip, à la qualité choisie, à côté de l'original.
    func trim(_ clip: Clip, from a: Double, to b: Double) async -> URL? {
        let asset = AVURLAsset(url: clip.url)
        guard let v = try? await asset.loadTracks(withMediaType: .video).first,
              let au = try? await asset.loadTracks(withMediaType: .audio).first else { return nil }
        let dur = (try? await asset.load(.duration)) ?? .zero
        let start = max(.zero, CMTime(seconds: a, preferredTimescale: 600))
        let end = min(dur, CMTime(seconds: b, preferredTimescale: 600))
        guard end > start else { return nil }
        let range = CMTimeRangeFromTimeToTime(start: start, end: end)

        let comp = AVMutableComposition()
        guard let cv = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let ca = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        do {
            try cv.insertTimeRange(range, of: v, at: .zero)
            try ca.insertTimeRange(range, of: au, at: .zero)
        } catch { return nil }

        let out = clip.url.deletingLastPathComponent()
            .appendingPathComponent(clip.name + " · coupe." + clip.url.pathExtension)
        try? FileManager.default.removeItem(at: out)
        let presets = AVAssetExportSession.exportPresets(compatibleWith: asset)
        let pick = ["Highest", "AppleHDTV", "HEVCHighestQuality", "AVAssetExportPresetHighestQuality"]
            .first { presets.contains($0) } ?? presets.first ?? AVAssetExportPresetHighestQuality
        guard let ex = AVAssetExportSession(asset: comp, presetName: pick) else { return nil }
        ex.outputURL = out
        ex.outputFileType = clip.url.pathExtension == "mov" ? .mov : .mp4
        ex.shouldOptimizeForNetworkUse = false
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            ex.exportAsynchronously { c.resume() }
        }
        return ex.status == .completed ? out : nil
    }
}

// MARK: - Application

@main
struct PrismeApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    @StateObject var app = AppState()

    var body: some Scene {
        WindowGroup("Prisme") {
            ContentView().environmentObject(app)
                .frame(minWidth: 900, idealWidth: 1180, minHeight: 560, idealHeight: 700)
                .background(Palette.ink)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 1180, height: 700)      // premier lancement : plus laisse au hasard d’AppKit
        .windowResizability(.contentSize)            // la fenetre ne peut pas descendre sous le minimum du contenu
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unifiedCompact)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Enregistrer") {
                Button(app.recording ? "Arrêter" : "Démarrer") { app.toggleRecord() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                Button("Sources") { Task { await app.refresh() } }
                    .keyboardShortcut("r", modifiers: [.command])
            }
        }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
}
