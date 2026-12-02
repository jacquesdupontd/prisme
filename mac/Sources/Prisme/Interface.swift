// PRISME · interface — encre / os / vermillon, une seule géométrie facettée
import SwiftUI
import AppKit
import AVFoundation
import AVKit
import ScreenCaptureKit

enum Palette {
    static let ink  = Color(.sRGB, red: 8/255,  green: 12/255,  blue: 14/255,  opacity: 1)
    static let ink2 = Color(.sRGB, red: 14/255, green: 20/255,  blue: 23/255,  opacity: 1)
    static let sigC = Color(.sRGB, red: 224/255, green: 81/255, blue: 47/255,  opacity: 1)
    static func bone(_ a: Double) -> Color { Color(.sRGB, red: 237/255, green: 230/255, blue: 217/255, opacity: a) }
    static func sig(_ a: Double) -> Color { Color(.sRGB, red: 224/255, green: 81/255, blue: 47/255, opacity: a) }
    /// facette : 0 = encre, 1 = os
    static func facet(_ l: Double) -> Color {
        Color(.sRGB, red: 8/255 + (237/255 - 8/255) * l,
                   green: 12/255 + (230/255 - 12/255) * l,
                   blue: 14/255 + (217/255 - 14/255) * l, opacity: 1)
    }
}

// MARK: - fond facetté

private struct Facet { let p: [CGPoint]; let sig: Bool; let seed: Double }

private enum Facets {
    static let all: [Facet] = make()
    static func make() -> [Facet] {
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func rnd() -> Double {
            seed = seed &* 6_402_050_773_647_912_185 &+ 1_442_695_040_888_963_407
            return Double(seed >> 11) / Double(1 << 53)
        }
        let cols = 11, rows = 7, w = cols + 1
        var pts: [CGPoint] = []
        for r in 0...rows {
            for c in 0...cols {
                pts.append(CGPoint(x: CGFloat(c) / CGFloat(cols) + CGFloat(rnd() - 0.5) * 0.10,
                                   y: CGFloat(r) / CGFloat(rows) + CGFloat(rnd() - 0.5) * 0.14))
            }
        }
        var out: [Facet] = []
        for r in 0..<rows {
            for c in 0..<cols {
                let i = r * w + c
                let a = pts[i], b = pts[i + 1], cc = pts[i + w], d = pts[i + w + 1]
                if (r + c) % 2 == 0 {
                    out.append(Facet(p: [a, b, d], sig: rnd() < 0.035, seed: rnd()))
                    out.append(Facet(p: [a, d, cc], sig: rnd() < 0.035, seed: rnd()))
                } else {
                    out.append(Facet(p: [a, b, cc], sig: rnd() < 0.035, seed: rnd()))
                    out.append(Facet(p: [b, d, cc], sig: rnd() < 0.035, seed: rnd()))
                }
            }
        }
        return out
    }
}

struct LowPoly: View {
    var active = false
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.ink))
                for f in Facets.all {
                    let pts = f.p.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
                    var p = Path()
                    p.move(to: pts[0]); p.addLine(to: pts[1]); p.addLine(to: pts[2]); p.closeSubpath()
                    let cy = (pts[0].y + pts[1].y + pts[2].y) / 3
                    let wave = 0.5 + 0.5 * sin(t * 0.22 + Double(pts[0].x + pts[1].y) * 0.0026)
                    let depth = 1 - Double(cy / max(1, size.height)) * 0.34
                    var l = (0.028 + wave * 0.045 + f.seed * 0.014 + (active ? 0.035 : 0)) * depth
                    l = min(0.23, l)
                    if f.sig {
                        let c = Double(0.06 + f.seed * 0.16 + (active ? 0.08 : 0))
                        ctx.fill(p, with: .color(Color(.sRGB, red: 8/255 + (224/255 - 8/255) * c,
                                                        green: 12/255 + (81/255 - 12/255) * c,
                                                        blue: 14/255 + (47/255 - 14/255) * c, opacity: 1)))
                        ctx.stroke(p, with: .color(Palette.sig(0.42)), lineWidth: 1)   // EXEMPT: arête du fond facetté : le dessin du FOND, pas un contour de surface
                    } else {
                        ctx.fill(p, with: .color(Palette.facet(l)))
                        ctx.stroke(p, with: .color(Palette.facet(min(0.30, l * 1.5 + 0.02))), lineWidth: 1)   // EXEMPT: arête du fond facetté : le dessin du FOND, pas un contour de surface
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - atomes

struct Wordmark: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            PrismMark().frame(width: 21, height: 21).foregroundColor(Palette.sigC)
            Text("PRISME")
                .font(.system(size: 19, weight: .regular, design: .serif))
                .tracking(7)
                .foregroundColor(Palette.bone(0.94))
                .lineLimit(1).fixedSize()   // jamais « PRISM / E » : le mot ne se replie pas
            Text("capture · mac")
                .font(.system(size: 8.5, weight: .medium)).tracking(2.6)
                .foregroundColor(Palette.bone(0.28))
                    .lineLimit(1).fixedSize()
        }
    }
}

struct PrismMark: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let R = min(w, h) * 0.058        // voyant « rec » ~ 11,7 % de la largeur
            ZStack(alignment: .topLeading) {
                Path { p in p.move(to: .init(x: w*0.50, y: h*0.083)); p.addLine(to: .init(x: w*0.917, y: h*0.883)); p.addLine(to: .init(x: w*0.083, y: h*0.883)); p.closeSubpath() }
                    .fill(Palette.bone(0.88))
                Path { p in p.move(to: .init(x: w*0.50, y: h*0.083)); p.addLine(to: .init(x: w*0.917, y: h*0.883)); p.addLine(to: .init(x: w*0.50, y: h*0.883)); p.closeSubpath() }
                    .fill(Palette.bone(1))            // facette droite, la plus claire
                Path { p in p.move(to: .init(x: w*0.50, y: h*0.433)); p.addLine(to: .init(x: w*0.717, y: h*0.767)); p.addLine(to: .init(x: w*0.283, y: h*0.767)); p.closeSubpath() }
                    .fill(Palette.ink.opacity(0.94))  // triangle interieur = trou dans l'os
                Path { p in p.move(to: .init(x: w*0.50, y: h*0.433)); p.addLine(to: .init(x: w*0.717, y: h*0.767)); p.addLine(to: .init(x: w*0.50, y: h*0.767)); p.closeSubpath() }
                    .fill(Palette.ink.opacity(0.55))  // la facette laisse transparaître l'os
                Circle().fill(Palette.sigC)
                    .frame(width: R*2, height: R*2)
                    .position(x: w*0.5, y: h*0.65)    // le voyant, vermillon vif
            }
        }
    }
}

struct Chip: View {
    let label: String; var sub: String? = nil; var on: Bool; let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.system(size: 11, weight: on ? .semibold : .regular))
                if let s = sub { Text(s).font(.system(size: 11, weight: .medium, design: .monospaced)) }
            }
            .foregroundColor(on ? Palette.bone(1) : Palette.bone(0.55))
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 3).fill(on ? Palette.sig(0.22) : Palette.bone(0.055)))
        }.buttonStyle(.plain)
    }
}

struct Row: View {
    let title: String; var note: String? = nil; var on: Bool; let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 12)).foregroundColor(Palette.bone(0.85))
                    if let n = note { Text(n).font(.system(size: 10)).foregroundColor(Palette.bone(0.32)) }
                }
                Spacer()
                Capsule().fill(on ? Palette.sig(0.34) : Palette.bone(0.13))
                    .frame(width: 32, height: 17)
                    .overlay(Circle().fill(on ? Palette.sigC : Palette.bone(0.5)).frame(width: 11, height: 11)
                        .offset(x: on ? 7 : -7))
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).frame(minHeight: 30)
    }
}

struct Ghost: View {
    let title: String; var danger = false; let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            Text(title).font(.system(size: 11.5))
                .foregroundColor(danger ? Palette.sig(0.95) : Palette.bone(0.75))
                .padding(.horizontal, 11).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 3).fill(danger ? Palette.sig(0.15) : Palette.bone(0.075)))
        }.buttonStyle(.plain)
    }
}

struct GroupLabel: View {
    let t: String; var right: String? = nil
    var body: some View {
        HStack {
            Text(t.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(2.2)
                .foregroundColor(Palette.bone(0.42))
            Spacer()
            if let r = right { Text(r).font(.system(size: 10, design: .monospaced)).foregroundColor(Palette.sig(0.95)) }
        }
    }
}

// MARK: - racine

struct ContentView: View {
    @EnvironmentObject var app: AppState
    @State private var tab = 0
    var body: some View {
        ZStack {
            LowPoly(active: app.recording)
            VStack(spacing: 0) {
                HStack(spacing: 22) {
                    Wordmark()
                    Spacer(minLength: 8)
                    ForEach(Array(["enregistrer", "bibliothèque", "diagnostics"].enumerated()), id: \.offset) { i, n in
                        Button { tab = i } label: {
                            VStack(spacing: 5) {
                                Text(n.uppercased()).font(.system(size: 10, weight: tab == i ? .semibold : .regular)).tracking(1.8)
                                    .foregroundColor(tab == i ? Palette.bone(1) : Palette.bone(0.42))
                                Rectangle().fill(tab == i ? Palette.sigC : Color.clear).frame(height: 2)   // EXEMPT: indicateur d’onglet actif (un etat, comme ::after sur le web)
                            }
                        }.buttonStyle(.plain)
                    }
                    Circle().fill(app.recording ? Palette.sigC : Palette.bone(0.28)).frame(width: 7, height: 7)
                }
                // .windowStyle(.hiddenTitleBar) : le contenu passe sous les feux tricolores,
                // on leur laisse 78 pt a gauche (3 boutons ~13 pt + espacements + marge).
                .padding(.leading, 78).padding(.trailing, 20)
                .padding(.top, 16).padding(.bottom, 12)


                Group {
                    if tab == 0 { CaptureView() }
                    else if tab == 1 { ScrollView(showsIndicators: false) { LibraryView() } }
                    else { ScrollView(showsIndicators: false) { DiagView() } }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Palette.ink)
        .sheet(item: $app.playing) { PlayerSheet(clip: $0) }
        .overlay(alignment: .bottom) {
            if let e = app.error {
                Text(e).font(.system(size: 11.5)).foregroundColor(Palette.ink)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 3).fill(Palette.sigC))
                    .padding(.bottom, 104)
                    .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 5) { app.error = nil } }
            }
        }
        .task { await app.refresh(); await app.reload() }
    }
}

// MARK: - enregistrer

struct CaptureView: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        // ANCHOR : la barre du bas ne peut pas être cachée.
        // Le dock est posé en safeAreaInset : SwiftUI lui donne sa hauteur AVANT les panneaux, qui reçoivent
        // le reste (minHeight 0, rognés) et défilent à l'intérieur. Quelle que soit la taille de la fenêtre,
        // la barre reste entière en bas ; en largeur, elle range ses cases (ViewThatFits) au lieu de les couper.
        HStack(alignment: .top, spacing: 12) {
            SourcesPanel().frame(maxWidth: .infinity, maxHeight: .infinity)
            SettingsPanel().frame(width: 320).frame(maxHeight: .infinity)
        }
        .padding([.horizontal, .top], 16)
        .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .clipped()
        .safeAreaInset(edge: .bottom, spacing: 0) { Dock() }
    }
}

struct SourcesPanel: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                GroupLabel(t: "source")
                Ghost(title: app.granted ? "Rafraîchir" : "Autoriser") {
                    if app.granted { Task { await app.refresh() } } else { app.ask() }
                }
            }
            ScrollView(showsIndicators: false) {
              VStack(alignment: .leading, spacing: 10) {
            if !app.granted {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle").foregroundColor(Palette.sigC)
                    Text("Prisme n’a pas encore le droit d’enregistrer l’écran.")
                        .font(.system(size: 11.5)).foregroundColor(Palette.bone(0.75))
                    Spacer()
                    Ghost(title: "Réglages système") { app.openPrivacy() }
                }.padding(10).background(RoundedRectangle(cornerRadius: 3).fill(Palette.sig(0.08)))
            }

            Text("BUREAUX").font(.system(size: 9, weight: .semibold)).tracking(2)
                .foregroundColor(Palette.bone(0.35)).padding(.top, 4)
            ForEach(Array(app.share.displays.enumerated()), id: \.offset) { i, d in
                pick(.display(i), "Écran \(i + 1) · \(d.width) × \(d.height)",
                     d == app.share.displays.first ? "principal" : "secondaire")
            }
            if app.share.displays.isEmpty { Empty("Aucun écran détecté.") }

            Text("FENÊTRES").font(.system(size: 9, weight: .semibold)).tracking(2)
                .foregroundColor(Palette.bone(0.35)).padding(.top, 8)
                VStack(spacing: 4) {
                    ForEach(Array(app.share.windows.prefix(60)), id: \.self) { w in
                        pick(.window(w), app.share.title(w),
                             "\(Int(w.frame.width)) × \(Int(w.frame.height))")
                    }
                    if app.share.windows.isEmpty { Empty("Aucune fenêtre. Choisis un bureau.") }
                }
              }
            }
        }
        .padding(14)
        .frame(minHeight: 0, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 4).fill(Palette.bone(0.058)))
    }

    func pick(_ t: CaptureTarget, _ a: String, _ b: String) -> some View {
        let on = app.target == t
        return Button { app.target = t } label: {
            HStack(spacing: 9) {
                Image(systemName: t.id.hasPrefix("display") ? "rectangle.on.rectangle" : "macwindow")
                    .foregroundColor(on ? Palette.sigC : Palette.bone(0.4)).font(.system(size: 11))
                Text(a).font(.system(size: 12)).foregroundColor(Palette.bone(0.88)).lineLimit(1)
                Spacer()
                Text(b).font(.system(size: 10, design: .monospaced)).foregroundColor(Palette.bone(0.34)).lineLimit(1)
            }
            .padding(.horizontal, 9).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 3).fill(on ? Palette.sig(0.17) : Palette.bone(0.05)))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct Empty: View {
    let t: String; init(_ t: String) { self.t = t }
    var body: some View { Text(t).font(.system(size: 11)).foregroundColor(Palette.bone(0.32)).padding(8) }
}

struct SettingsPanel: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        // Les reglages peuvent depasser n’importe quelle hauteur de fenetre : ils defilent.
        // Sans ScrollView, leur hauteur naturelle chassait le dock hors de la fenetre.
        ScrollView(showsIndicators: false) {
          VStack(alignment: .leading, spacing: 14) {
            GroupLabel(t: "définition", right: app.estimatePerMin)
            HStack(spacing: 5) {
                ForEach(Quality.allCases) { q in
                    Chip(label: q.rawValue, sub: q.pair.map { "\($0.h)p" } ?? "natif", on: app.set.quality == q) {
                        app.set.quality = q; app.set.mbps = q.mbps; app.persist()
                    }
                }
            }
            GroupLabel(t: "débit", right: "\(app.set.mbps) Mb/s")
            Slider(value: Binding(get: { Double(app.set.mbps) }, set: { app.set.mbps = Int($0); app.persist() }), in: 2...160, step: 1)
                .tint(Palette.sigC)
            GroupLabel(t: "codec · conteneur")
            HStack(spacing: 5) {
                ForEach(Codec.allCases) { c in
                    Chip(label: c.rawValue, sub: "." + c.container, on: app.set.codec == c) {
                        app.set.codec = c; app.persist()
                    }
                }
            }
            Text(app.set.codec.note).font(.system(size: 10)).foregroundColor(Palette.bone(0.32))
            GroupLabel(t: "images / s")
            HStack(spacing: 5) {
                ForEach([24, 30, 60, 120], id: \.self) { f in
                    Chip(label: "\(f)", on: app.set.fps == f) { app.set.fps = f; app.persist() }
                }
            }
            GroupLabel(t: "audio")
            Row(title: "Sortie audio par défaut", note: "sans périphérique agrégé", on: app.set.systemAudio) {
                app.set.systemAudio.toggle(); app.persist()
            }
            if #available(macOS 15.0, *) {
                Row(title: "Microphone", note: "capturé par ScreenCaptureKit", on: app.set.mic) {
                    app.set.mic.toggle(); app.persist()
                }
            }
            Row(title: "Curseur visible", note: nil, on: app.set.cursor) { app.set.cursor.toggle(); app.persist() }
            GroupLabel(t: "dossier")
            Button { app.pickFolder() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "folder").foregroundColor(Palette.bone(0.45))
                    Text(app.set.folder).font(.system(size: 10.5, design: .monospaced))
                        .foregroundColor(Palette.bone(0.7)).lineLimit(1).truncationMode(.middle)
                    Spacer()
                }.padding(9).background(RoundedRectangle(cornerRadius: 3).fill(Palette.bone(0.065)))
            }.buttonStyle(.plain)
          }
          .padding(14)
        }
        .background(RoundedRectangle(cornerRadius: 4).fill(Palette.bone(0.058)))
    }
}

/// La barre d'enregistrement. Une grille à deux rangées : les libellés sur une ligne, les valeurs sur une
/// autre, alignées sur leur ligne de base, quelle que soit la taille du chiffre. Quand la fenêtre se resserre,
/// ViewThatFits retire d'abord l'état, puis l'audio, puis les images : le bouton et la durée restent toujours.
struct Dock: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        HStack(alignment: .center, spacing: 24) {
            RecordButton()
            ViewThatFits(in: .horizontal) {
                stats(images: true, audio: true, etat: true)
                stats(images: true, audio: true, etat: false)
                stats(images: true, audio: false, etat: false)
                stats(images: false, audio: false, etat: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 13).padding(.trailing, 20).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 5).fill(Palette.ink2))
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 14)
    }

    private func lab(_ t: String) -> some View {
        Text(t.uppercased()).font(.system(size: 8.5, weight: .semibold)).tracking(1.9)
            .foregroundColor(Palette.bone(0.36)).lineLimit(1).fixedSize()
    }
    private func val(_ t: String) -> some View {
        Text(t).font(.system(size: 15, design: .monospaced)).monospacedDigit()
            .foregroundColor(Palette.bone(0.82)).lineLimit(1).fixedSize()
    }
    private var etat: String {
        if !app.status.isEmpty { return app.status }
        return app.recording ? "en cours" : "prêt · aucune limite de durée"
    }

    /// Le ressort qui pousse l'état à droite. PAS un Spacer : dans une Grid, un Spacer n'a pas d'axe et s'étire aussi
    /// en HAUTEUR ; le dock prenait alors toute la fenêtre et écrasait les panneaux en un bandeau (rendu du 02/12).
    private var ressort: some View {
        Color.clear.frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity).frame(height: 0)
    }

    private func stats(images: Bool, audio: Bool, etat avecEtat: Bool) -> some View {
            // l'état est une colonne de la MÊME grille (après un ressort) : son libellé tombe sur la ligne des autres
            Grid(alignment: .leading, horizontalSpacing: 30, verticalSpacing: 6) {
                GridRow {
                    lab("durée")
                    if images { lab("images") }
                    if audio { lab("audio") }
                    lab("niveau")
                    if avecEtat { ressort; lab("état").gridColumnAlignment(.trailing) }
                }
                GridRow(alignment: .lastTextBaseline) {
                    Text(app.elapsedText).font(.system(size: 26, weight: .regular, design: .monospaced))
                        .monospacedDigit().lineLimit(1).fixedSize()
                        .foregroundColor(app.recording ? Palette.sigC : Palette.bone(0.95))
                    if images { val("\(app.counters.frames)") }
                    if audio { val("\(app.counters.audio)") }
                    Capsule().fill(Palette.bone(0.10)).frame(width: 96, height: 5)
                        .overlay(alignment: .leading) {
                            GeometryReader { g in
                                Capsule().fill(Palette.sigC)
                                    .frame(width: max(3, g.size.width * CGFloat(min(1, app.counters.peak))))
                            }
                        }
                        // pas de texte : sa « ligne de base » est posée 4 pt sous la capsule,
                        // ce qui la centre sur la hauteur des chiffres voisins
                        .alignmentGuide(.lastTextBaseline) { d in d[.bottom] + 4 }
                    if avecEtat {
                        ressort
                        Text(etat).font(.system(size: 11.5)).foregroundColor(Palette.bone(0.5))
                            // entier ou absent : s'il ne tient pas, ViewThatFits passe à la variante sans état
                            // (un « prêt · auc…e de durée » coupé au milieu, à 900 pt, au rendu du 02/12)
                            .lineLimit(1).fixedSize()
                    }
                }
            }
    }
}

/// Le bouton : os et point vermillon au repos, vermillon et carré d'arrêt pendant l'enregistrement.
/// Largeur fixe (les deux libellés tiennent), jamais tronqué ; un halo, pas un trait, bat pendant la prise.
struct RecordButton: View {
    @EnvironmentObject var app: AppState
    @State private var beat = false
    var body: some View {
        Button { app.toggleRecord() } label: {
            HStack(spacing: 10) {
                ZStack {
                    if app.recording {
                        RoundedRectangle(cornerRadius: 2.5).fill(Color.white).frame(width: 12, height: 12)
                    } else {
                        Circle().fill(Palette.sigC).frame(width: 14, height: 14)
                    }
                }.frame(width: 15, height: 15)
                Text(app.recording ? "Arrêter" : "Enregistrer")
                    .font(.system(size: 14, weight: .semibold)).lineLimit(1).fixedSize()
                Spacer(minLength: 6)
                Text("⇧⌘R").font(.system(size: 10, weight: .medium, design: .monospaced))
                    .opacity(0.5).fixedSize()
            }
            .foregroundColor(app.recording ? Color.white : Palette.ink)
            .padding(.leading, 17).padding(.trailing, 18)
            .frame(width: 196, height: 46)
            .background(Capsule().fill(app.recording ? Palette.sigC : Palette.bone(1)))
            .shadow(color: Palette.sig(app.recording ? (beat ? 0.55 : 0.12) : 0), radius: beat ? 16 : 5)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).fixedSize()
        .help(app.recording ? "Arrêter l’enregistrement (⇧⌘R)" : "Démarrer l’enregistrement (⇧⌘R)")
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { beat = true } }
    }
}

// MARK: - bibliothèque

struct LibraryView: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                GroupLabel(t: "bibliothèque", right: "\(app.clips.count) clips")
                Spacer()
                Ghost(title: "Ouvrir le dossier") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: app.set.folder, isDirectory: true))
                }
                Ghost(title: "Rafraîchir") { Task { await app.reload() } }
            }
            if app.clips.isEmpty {
                VStack(spacing: 12) {
                    PrismMark().frame(width: 44, height: 44)   // le voyant vermillon reste vif : plus de teinte globale
                    Text("Aucun clip dans\n" + app.set.folder)
                        .font(.system(size: 12)).foregroundColor(Palette.bone(0.4))
                        .multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 12)], spacing: 12) {
                        ForEach(app.clips) { c in ClipCard(clip: c) }
                    }.padding(.vertical, 4)
                }
            }
        }.padding(16)
    }
}

struct ClipCard: View {
    @EnvironmentObject var app: AppState
    let clip: AppState.Clip
    @State private var size = ""
    @State private var dur = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                Rectangle().fill(Palette.ink).frame(height: 132)
                Image(nsImage: Thumbnail.make(clip.url)).resizable().scaledToFill()
                    .frame(width: 250, height: 132).clipped()
                Text(dur).font(.system(size: 10, design: .monospaced))
                    .padding(3).background(Color.black.opacity(0.7)).foregroundColor(Palette.bone(0.9))
                    .padding(6)
            }
            .overlay(Rectangle().fill(Palette.bone(0.08)).frame(height: 1), alignment: .bottom)
            VStack(alignment: .leading, spacing: 5) {
                Text(clip.name).font(.system(size: 12)).foregroundColor(Palette.bone(0.92)).lineLimit(1)
                Text(clip.ext + " · " + size).font(.system(size: 10, design: .monospaced)).foregroundColor(Palette.bone(0.36))
                HStack(spacing: 5) {
                    Ghost(title: "Lire") { app.playing = clip }
                    Ghost(title: "QuickTime") { app.openExternal(clip) }
                    Spacer()
                    Ghost(title: "⌫", danger: true) {
                        try? FileManager.default.trashItem(at: clip.url, resultingItemURL: nil)
                        Task { await app.reload() }
                    }
                }.padding(.top, 2)
            }.padding(10)
        }
        .background(RoundedRectangle(cornerRadius: 4).fill(Palette.bone(0.062)))
        .task {
            let a = AVURLAsset(url: clip.url)
            if let d = try? await a.load(.duration) {
                dur = String(format: "%02d:%02d:%02d", Int(d.seconds) / 3600, Int(d.seconds) / 60 % 60, Int(d.seconds) % 60)
            }
            let vals = try? clip.url.resourceValues(forKeys: [.fileSizeKey])
            if let n = vals?.fileSize { size = String(format: "%0.1f Mo", Double(n) / 1_048_576) }
        }
    }
}

enum Thumbnail {
    static func make(_ url: URL) -> NSImage {
        let img = NSImage(size: CGSize(width: 250, height: 132))
        img.lockFocus()
        NSColor(white: 0.04, alpha: 1).setFill()
        NSRect(origin: .zero, size: img.size).fill()
        let item = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        item.appliesPreferredTrackTransform = true
        item.maximumSize = CGSize(width: 500, height: 264)
        if let cg = try? item.copyCGImage(at: CMTime(seconds: 0.5, preferredTimescale: 600), actualTime: nil) {
            NSImage(cgImage: cg, size: img.size).draw(in: NSRect(origin: .zero, size: img.size))
        }
        img.unlockFocus()
        return img
    }
}

// MARK: - lecteur + coupe

struct PlayerSheet: View {
    @EnvironmentObject var app: AppState
    let clip: AppState.Clip
    @State private var player = AVPlayer()
    @State private var dur = 0.0
    @State private var a = 0.0
    @State private var b = 0.0
    @State private var msg = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("banc de montage").font(.system(size: 9, weight: .semibold)).tracking(2.4)
                        .foregroundColor(Palette.sigC)
                    TextField("nom", text: .constant(clip.name)).textFieldStyle(.plain)
                        .font(.system(size: 17, design: .serif)).foregroundColor(Palette.bone(0.95))
                }
                Spacer()
                Ghost(title: "Fermer") { dismiss() }
            }
            AVPlayerViewRep(player: player).frame(height: 380)
                .background(Color.black)
            VStack(spacing: 6) {
                Text("début de la coupe").font(.system(size: 9)).tracking(1.6).foregroundColor(Palette.bone(0.35))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Slider(value: $a, in: 0...max(0.1, dur)) { Text("A") }
                    .tint(Palette.bone(0.7))
                Text("fin de la coupe").font(.system(size: 9)).tracking(1.6).foregroundColor(Palette.bone(0.35))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Slider(value: $b, in: 0...max(0.1, dur)) { Text("B") }
                    .tint(Palette.sigC)
            }
            HStack {
                Text(String(format: "A %0.1fs · B %0.1fs · %0.1fs", a, b, max(0, b - a)))
                    .font(.system(size: 11, design: .monospaced)).foregroundColor(Palette.bone(0.6))
                Spacer()
                Ghost(title: "Écouter A→B") {
                    player.seek(to: CMTime(seconds: a, preferredTimescale: 600))
                    player.play()
                }
                Ghost(title: "Tout") { a = 0; b = dur }
                Button {
                    let range = max(0, b - a)
                    Task {
                        msg = "coupe…"
                        if let u = await app.trim(clip, from: a, to: b) {
                            msg = "coupure enregistrée · " + u.lastPathComponent
                            await app.reload()
                        } else { msg = "coupe impossible" }
                    }
                    _ = range
                } label: {
                    Text("Exporter la coupe").font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Palette.ink).padding(.horizontal, 14).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 3).fill(Palette.bone(0.95)))
                }.buttonStyle(.plain)
            }
            if !msg.isEmpty { Text(msg).font(.system(size: 11)).foregroundColor(Palette.bone(0.5)) }
        }
        .padding(18)
        .frame(width: 620)
        .background(Palette.ink2)
        .task {
            let asset = AVURLAsset(url: clip.url)
            if let d = try? await asset.load(.duration) { dur = max(0.1, d.seconds); a = 0; b = dur }
            player.replaceCurrentItem(with: AVPlayerItem(asset: asset))
            player.play()
        }
    }
}

struct AVPlayerViewRep: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let v = AVPlayerView()
        v.player = player
        v.controlsStyle = .inline
        v.showsFullScreenToggleButton = false
        v.videoGravity = .resizeAspect
        v.autoresizingMask = [.width, .height]
        return v
    }
    func updateNSView(_ v: AVPlayerView, context: Context) { v.player = player }
}

// MARK: - diagnostics

struct DiagView: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GroupLabel(t: "diagnostic", right: app.granted ? "capture autorisée" : "capture refusée")
            HStack(spacing: 8) {
                Ghost(title: app.granted ? "Rappel : autorisation déjà accordée" : "Demander l’accès") {
                    if !app.granted { app.ask() }
                }
                Ghost(title: "Réglages système → Enregistrement de l’écran") { app.openPrivacy() }
                Spacer()
            }
            Grid(alignment: .leading, horizontalSpacing: 22, verticalSpacing: 9) {
                diag("Identifiant", Bundle.main.bundleIdentifier ?? "—")
                diag("macOS", ProcessInfo.processInfo.operatingSystemVersionString)
                diag("Écrans / fenêtres", "\(app.share.displays.count) / \(app.share.windows.count)")
                diag("Images écrites", "\(app.counters.frames)")
                diag("Buffers audio", "\(app.counters.audio)   (crête \(String(format: "%0.2f", app.counters.peak)))")
                diag("Images écartées", "\(app.counters.dropped)")
                diag("Dossier", app.set.folder)
            }
            Divider().overlay(Palette.bone(0.1))
            Text("Si les images restent à 0 alors que l’autorisation semble cochée, la permission est obsolète (rebuild signé ad hoc). Relance l’exemplaire installé, puis au besoin :\n    tccutil reset ScreenCapture com.prisme.recorder")
                .font(.system(size: 11)).foregroundColor(Palette.bone(0.55))
            Spacer()
            Text("Audio système capté par ScreenCaptureKit — aucun périphérique agrégé, aucun pilote, aucune limite de durée.")
                .font(.system(size: 10.5)).foregroundColor(Palette.bone(0.35))
        }
        .padding(18)
    }
    func diag(_ k: String, _ v: String) -> some View {
        GridRow {
            Text(k).font(.system(size: 11)).foregroundColor(Palette.bone(0.42))
            Text(v).font(.system(size: 11.5, design: .monospaced)).foregroundColor(Palette.bone(0.88)).textSelection(.enabled)
        }
    }
}
