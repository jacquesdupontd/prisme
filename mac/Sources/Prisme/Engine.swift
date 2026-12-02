// PRISME · enregistreur d'écran natif Apple Silicon
// ScreenCaptureKit : l'audio de la sortie par défaut est capté directement,
// sans périphérique agrégé, sans pilote, sans limite de durée.
import Foundation
import ScreenCaptureKit
import AVFoundation
import CoreMedia
import CoreVideo
import VideoToolbox
import AppKit
import CoreGraphics

// MARK: - Réglages persistés

enum Quality: String, CaseIterable, Codable, Identifiable {
    case fhd = "Full HD", qhd = "QHD", uhd = "4K UHD", native = "Natif"
    var id: String { rawValue }
    var pair: (w: Int, h: Int)? {
        switch self {
        case .fhd: return (1920, 1080)
        case .qhd: return (2560, 1440)
        case .uhd: return (3840, 2160)
        case .native: return nil
        }
    }
    var mbps: Int {
        switch self { case .fhd: return 14; case .qhd: return 26; case .uhd: return 60; case .native: return 40 }
    }
}

enum Codec: String, CaseIterable, Codable, Identifiable {
    case h264 = "H.264", hevc = "HEVC · H.265", prores = "ProRes 422"
    var id: String { rawValue }
    var av: AVVideoCodecType {
        switch self {
        case .h264: return .h264
        case .hevc: return .hevc
        case .prores: return .proRes422
        }
    }
    var container: String { self == .prores ? "mov" : "mp4" }
    var note: String {
        switch self {
        case .h264: return "le plus compatible"
        case .hevc: return "deux fois plus léger à qualité égale"
        case .prores: return "montage · fichiers très lourds"
        }
    }
}

struct Settings: Codable {
    var quality: Quality = .qhd
    var codec: Codec = .h264
    var mbps: Int = 26
    var fps: Int = 30
    var systemAudio: Bool = true
    var mic: Bool = false
    var cursor: Bool = true
    var folder: String = NSHomeDirectory() + "/Movies/Prisme"
}

// MARK: - Cibles

enum CaptureTarget: Identifiable, Hashable {
    case display(Int)
    case window(SCWindow)

    var id: String {
        switch self {
        case .display(let i): return "display-\(i)"
        case .window(let w): return "win-\(w.windowID)"
        }
    }
    static func == (l: CaptureTarget, r: CaptureTarget) -> Bool { l.id == r.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

struct Shareables {
    var displays: [SCDisplay] = []
    var windows: [SCWindow] = []
    func title(_ w: SCWindow) -> String {
        let app = w.owningApplication?.applicationName ?? "fenêtre"
        let t = (w.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? app : app + " — " + t
    }
}

// MARK: - Moteur

final class Engine: NSObject, SCStreamOutput, SCStreamDelegate {

    enum EngineError: LocalizedError {
        case noPermission, noSource, noWriter(String), noFrames, interrupted(String)
        var errorDescription: String? {
            switch self {
            case .noPermission:  return "Autorisation d’enregistrement d’écran refusée."
            case .noSource:      return "Aucune source de capture."
            case .noWriter(let m): return "Échec de l’écriture : " + m
            case .noFrames:      return "Aucune image reçue — permission sans doute obsolète (voir Diagnostics)."
            case .interrupted(let m): return "Capture interrompue : " + m
            }
        }
    }

    // compteurs affichés dans les diagnostics
    private(set) var frames = 0
    private(set) var audioBuffers = 0
    private(set) var dropped = 0
    private(set) var pcmPeak: Float = 0
    var counters: (frames: Int, audio: Int, dropped: Int, peak: Float) { (frames, audioBuffers, dropped, pcmPeak) }

    private var stream: SCStream?
    private var wr: AVAssetWriter?
    private var vIn: AVAssetWriterInput?
    private var aIn: AVAssetWriterInput?
    private var began = false
    private var outURL: URL?
    private var lastError: String?
    private let q = DispatchQueue(label: "prisme.io", qos: .userInitiated)
    private let lock = RawLock()

    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }
    @discardableResult static func askPermission() -> Bool { CGRequestScreenCaptureAccess() }

    static func shareables() async -> Shareables {
        var s = Shareables()
        guard let c = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true) else { return s }
        let mine = ProcessInfo.processInfo.processIdentifier
        s.displays = c.displays
        s.windows = c.windows.filter {
            ($0.owningApplication?.processID ?? -1) != mine
                && $0.frame.width > 60 && $0.frame.height > 60
                && $0.windowLayer == 0 && $0.isOnScreen
        }
        return s
    }

    private static func stamp() -> String {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        return "Prisme " + f.string(from: Date())
    }

    // MARK: démarrage

    func start(target: CaptureTarget, set: Settings, content: Shareables) async throws -> URL {
        guard Engine.hasPermission else { throw EngineError.noPermission }

        let filter: SCContentFilter
        var src = CGSize(width: 1920, height: 1080)

        switch target {
        case .display(let i):
            guard i < content.displays.count else { throw EngineError.noSource }
            let d = content.displays[i]
            let mine = ProcessInfo.processInfo.processIdentifier
            let ex = content.windows.filter { $0.owningApplication?.processID == mine }
            filter = SCContentFilter(display: d, excludingWindows: ex)
            src = CGSize(width: CGFloat(d.width), height: CGFloat(d.height))
        case .window(let w):
            filter = SCContentFilter(desktopIndependentWindow: w)
            src = CGSize(width: max(2, w.frame.width), height: max(2, w.frame.height))
        }

        // on ne dépasse jamais la résolution réelle de la source
        var out = set.quality.pair.map { CGSize(width: CGFloat($0.w), height: CGFloat($0.h)) } ?? src
        out.width = min(out.width, src.width); out.height = min(out.height, src.height)
        let W = Int((out.width / 2).rounded(.down) * 2)
        let H = Int((out.height / 2).rounded(.down) * 2)
        guard W >= 2, H >= 2 else { throw EngineError.noSource }

        let dir = URL(fileURLWithPath: set.folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let ext = set.codec.container
        let url = dir.appendingPathComponent(Engine.stamp() + "." + ext)

        // ── écrivain : les deux inputs sont ajoutés AVANT startWriting,
        //    et la session démarre au premier PTS vidéo (origine temporelle unique) ──
        var comp: [String: Any] = [
            AVVideoAverageBitRateKey: set.mbps * 1_000_000,
            AVVideoMaxKeyFrameIntervalDurationKey: 2,
            AVVideoExpectedSourceFrameRateKey: set.fps
        ]
        if set.codec == .prores { comp.removeValue(forKey: AVVideoAverageBitRateKey) }
        var vset: [String: Any] = [
            AVVideoCodecKey: set.codec.av,
            AVVideoWidthKey: W,
            AVVideoHeightKey: H,
            AVVideoCompressionPropertiesKey: comp
        ]
        if set.codec != .prores {
            vset[AVVideoEncoderSpecificationKey] = [
                kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder as String: true
            ]
        }

        let writer = try AVAssetWriter(outputURL: url, fileType: ext == "mov" ? .mov : .mp4)
        let vi = AVAssetWriterInput(mediaType: .video, outputSettings: vset)
        vi.expectsMediaDataInRealTime = true
        let ai = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 256_000
        ])
        ai.expectsMediaDataInRealTime = true
        guard writer.canAdd(vi), writer.canAdd(ai) else { throw EngineError.noWriter("inputs refusés par le conteneur") }
        writer.add(vi); writer.add(ai)
        guard writer.startWriting() else { throw EngineError.noWriter(writer.error?.localizedDescription ?? "inconnu") }

        lock.with {
            wr = writer; vIn = vi; aIn = ai; began = false; outURL = url
            frames = 0; audioBuffers = 0; dropped = 0; pcmPeak = 0; lastError = nil
        }

        let cfg = SCStreamConfiguration()
        cfg.width = W; cfg.height = H
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(1, set.fps)))
        cfg.pixelFormat = kCVPixelFormatType_32BGRA
        cfg.queueDepth = 5
        cfg.showsCursor = set.cursor
        cfg.capturesAudio = set.systemAudio
        cfg.excludesCurrentProcessAudio = true
        cfg.sampleRate = 48_000
        cfg.channelCount = 2
        if #available(macOS 15.0, *) { cfg.captureMicrophone = set.mic }

        let sc = SCStream(filter: filter, configuration: cfg, delegate: self)
        try sc.addStreamOutput(self, type: .screen, sampleHandlerQueue: q)
        if set.systemAudio { try sc.addStreamOutput(self, type: .audio, sampleHandlerQueue: q) }
        try await sc.startCapture()
        stream = sc
        return url
    }

    // MARK: buffers

    func stream(_ s: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        let (w, vi, ai, began0) = lock.with { (wr, vIn, aIn, began) }
        var started = began0
        guard let w, let vi, let ai, w.status == .writing, sb.isValid, CMSampleBufferDataIsReady(sb) else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sb)
        guard pts.isNumeric else { return }

        switch type {
        case .screen:
            guard let atts = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let raw = atts.first?[.status] as? Int,
                  let st = SCFrameStatus(rawValue: raw), st == .complete
            else { dropped += 1; return }
            guard CMSampleBufferGetImageBuffer(sb) != nil else { return }
            if !started { lock.with { w.startSession(atSourceTime: pts); self.began = true }; started = true }
            guard vi.isReadyForMoreMediaData else { dropped += 1; return }
            if vi.append(sb) { frames += 1 } else { dropped += 1 }

        case .audio:
            audioBuffers += 1
            measure(sb)
            guard started else { return }        // pas encore d'origine : on écarte, jamais de décalage
            guard ai.isReadyForMoreMediaData else { dropped += 1; return }
            if !ai.append(sb) { dropped += 1 }

        default:
            // .microphone (macOS 15+) et les cas à venir : on ne les attend pas ici,
            // mais un switch partiel sur SCStreamOutputType est un avertissement
            // d'épuisement — « default » le couvre sans dépendre d'une version de SDK.
            break
        }
    }

    /// niveau crête du PCM : distingue « permission morte » de « scène silencieuse »
    private func measure(_ sb: CMSampleBuffer) {
        var peak: Float = 0
        defer { if peak > pcmPeak { pcmPeak = min(1, peak) } }
        guard let db = CMSampleBufferGetDataBuffer(sb) else { return }
        var len = 0
        var ptr: UnsafeMutablePointer<CChar>?
        guard CMBlockBufferGetDataPointer(db, atOffset: 0, lengthAtOffsetOut: nil,
                                          totalLengthOut: &len, dataPointerOut: &ptr) == kCMBlockBufferNoErr,
              let cbase = ptr, len > 0 else { return }
        let base = UnsafeMutableRawPointer(cbase)
        var isFloat = false, bits = 16
        if let fd = CMSampleBufferGetFormatDescription(sb),
           let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fd)?.pointee {
            bits = Int(asbd.mBitsPerChannel)
            isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        }
        if isFloat && bits == 32 {
            let p = base.assumingMemoryBound(to: Float.self)
            let n = min(len / 4, 4096)
            for i in 0..<n { let v = abs(p[i]); if v > peak { peak = v } }
        } else {
            let p = base.assumingMemoryBound(to: Int16.self)
            let n = min(len / 2, 8192)
            for i in 0..<n { let v = abs(Float(p[i]) / 32768.0); if v > peak { peak = v } }
        }
    }

    // MARK: arrêt

    func stop() async throws -> URL {
        if let s = stream { try? await s.stopCapture(); stream = nil }
        try? await Task.sleep(nanoseconds: 250_000_000)   // laisse les derniers buffers entrer
        let (w, vi, ai, url, f, err) = lock.with { (wr, vIn, aIn, outURL, frames, lastError) }
        guard let w, let url else { throw EngineError.noSource }
        vi?.markAsFinished(); ai?.markAsFinished()
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in w.finishWriting { c.resume() } }
        lock.with { wr = nil; vIn = nil; aIn = nil; began = false }
        if w.status != .completed {
            throw EngineError.noWriter(w.error?.localizedDescription ?? (err ?? "écriture incomplète"))
        }
        if f < 2 { throw EngineError.noFrames }
        return url
    }

    func stream(_ s: SCStream, didStopWithError error: Error) {
        lock.with { lastError = error.localizedDescription }
    }
}
