//
//  Controls.swift — panneau flottant de contrôle pendant l'enregistrement.
//
//  Il appartient à notre processus : le SCContentFilter du moteur exclut déjà
//  les fenêtres de notre PID (cf. Engine.start, cas .display), et la capture
//  d'une fenêtre isolée ne filme que cette fenêtre. Ce panneau n'est donc
//  jamais filmé — contrairement à un overlay web.
//
//  NSPanel + .nonactivatingPanel : on peut cliquer « Arrêter » sans voler
//  le focus clavier à l'application filmée.
//

import SwiftUI
import AppKit

@MainActor
final class Controls {
    static let shared = Controls()

    private var panel: NSPanel?
    private var obs: NSObjectProtocol?
    private weak var app: AppState?

    private init() {}

    /// Position : haut-centre de l'écran principal, sous la barre des menus.
    private func place(_ p: NSPanel) {
        guard let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        let size = p.frame.size
        p.setFrameTopLeftPoint(NSPoint(x: vf.midX - size.width / 2,
                                      y: vf.maxY - 12))
    }

    func show(_ state: AppState) {
        app = state
        if panel == nil {
            let v = ControlsView(app: state)
            let host = NSHostingView(rootView: v)
            host.setFrameSize(host.fittingSize)
            let p = NSPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
            p.contentView = host
            p.isFloatingPanel = true
            p.level = .statusBar                       // au-dessus de tout, y compris le plein écran
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary,
                                    .stationary, .ignoresCycle]
            p.hidesOnDeactivate = false
            p.isMovableByWindowBackground = true
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.isReleasedWhenClosed = false
            p.becomesKeyOnlyIfNeeded = true
            p.worksWhenModal = true
            panel = p
        }
        guard let p = panel else { return }
        if let cv = p.contentView {
            cv.layoutSubtreeIfNeeded()
            let s = cv.fittingSize
            if s.width > 10, s.height > 10 { p.setContentSize(s) }
        }
        place(p)
        p.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }
}

/// Petite pastille sombre, 2 couleurs, qui suit la charte de l'app.
struct ControlsView: View {
    @ObservedObject var app: AppState

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                Circle().fill(Palette.sigC).frame(width: 9, height: 9)
                    .opacity(app.recording ? 1 : 0.25)
                Text(app.elapsedText)
                    .font(.system(size: 21, weight: .regular, design: .monospaced))
                    .foregroundColor(Palette.bone(0.95))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("\(app.counters.frames) images")
                    .font(.system(size: 10))
                    .foregroundColor(Palette.bone(0.55))
                Text(app.status.isEmpty ? "en cours" : app.status)
                    .font(.system(size: 10))
                    .foregroundColor(Palette.bone(0.30))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 150, alignment: .leading)
                Capsule().fill(Palette.bone(0.10)).frame(width: 84, height: 3)
                    .overlay(alignment: .leading) {
                        GeometryReader { g in
                            Capsule().fill(Palette.sigC)
                                .frame(width: max(2, g.size.width * CGFloat(min(1, app.counters.peak))))
                        }
                    }
            }
            .padding(.leading, 4)

            Button(action: { app.toggleRecord() }) {
                HStack(spacing: 7) {
                    RoundedRectangle(cornerRadius: 1.5).fill(Palette.ink).frame(width: 9, height: 9)
                    Text("Arrêter").font(.system(size: 12, weight: .semibold))
                }
                    .foregroundColor(Palette.ink)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 99).fill(Palette.sigC))
            }
            .buttonStyle(.plain)
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .help("⌘⇧R")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 12)
            .fill(Color(.sRGB, red: 9 / 255, green: 13 / 255, blue: 15 / 255, opacity: 0.96)))
        .fixedSize()
    }
}
