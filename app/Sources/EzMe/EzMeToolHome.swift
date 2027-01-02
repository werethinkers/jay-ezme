// EzMeToolHome.swift
// What people see on the Tools page: what KeyDo does for them, not a list of small utilities and not a list of apps.
// Each tile shows the sentence that does the same by voice. Small tools have no tile; the box at the top and the voice still find them.
import SwiftUI
import AppKit

@MainActor struct KDToolHome: View {
    var open: (KDToolTarget) -> Void
    @AppStorage("keydoToolsMore") private var more = false

    private static let coral = Color(red: 0.988, green: 0.467, blue: 0.302), sky = Color(red: 0.749, green: 0.878, blue: 0.925), sun = Color(red: 0.965, green: 0.761, blue: 0.110), mint = Color(red: 0.757, green: 0.890, blue: 0.780), rose = Color(red: 0.965, green: 0.776, blue: 0.800), lilac = Color(red: 0.808, green: 0.780, blue: 0.953)

    /// A sentence, done as if it had been said.
    static func say(_ words: String) { KDBoxDo.start("phrase", values: ["text": words], input: KDBoxInput(), app: nil) }
    private func card(_ change: (inout KDCard) -> Void) {
        var card = KDCard(); change(&card)
        KDCardTray.shared.show(card, app: nil) { _ in open(.page(KDPlaces.cards)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            // Two halves, so the edges meet the four columns below at every width.
            HStack(spacing: 14) {
                KDTalkTile().frame(maxWidth: .infinity)
                HStack(spacing: 14) {
                    if KDBusiness.owner { KDFeature(title: "Live report", say: "live report of Ezyourlife", ground: Self.sun, art: .bars) { KDBusiness.report(aloud: KDAssistant.spoken) }.frame(maxWidth: .infinity) } else {
                        KDFeature(title: "Invoice", say: "make an invoice for Emma", ground: Self.sun, art: .prints(["invoice-side", "invoice-amount", "invoice-bold"], false)) { Self.say("make an invoice") }.frame(maxWidth: .infinity)
                    }
                    KDFeature(title: "Your day", say: "brief me", ground: Self.sky, art: .day) { Self.say("brief me") }.frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity)
            }
            part("Make") {
                GridRow {
                    KDFeature(title: "Photo card", say: "birthday card for Emma", ground: Self.coral, art: .prints(["sticker", "bloom", "cover"], false)) { card { $0.design = "bloom" } }
                    KDFeature(title: "Certificate", say: "certificate for Olivia", ground: Self.lilac, art: .prints(["certposter", "certseal"], true)) { card { $0.occasion = "certificate"; $0.design = "certseal"; $0.size = "wide" } }
                    KDFeature(title: "Edit a video", say: "edit my video", ground: Self.mint, art: .film) { KDFilmDesk.open() }
                    KDFeature(title: "Copy a style", say: "make this video like another video", ground: Self.rose, art: .twins) { KDFilmDesk.open("make this video like another video") }
                }
                GridRow {
                    KDFeature(title: "Post of the day", say: "make today\u{2019}s post", ground: Self.sun, art: .post) { KDDailyPost.make() }
                    KDFeature(title: "Picture", say: "make a picture of a red car", ground: Self.sky, art: .picture) { open(.ask("make a picture of ")) }
                    KDFeature(title: "Poster", say: "make a poster for summer", ground: Self.coral, art: .prints(["poster-sale", "poster-summer", "poster-winter"], false)) { Self.say("make a poster") }
                    KDFeature(title: "Ideas board", say: "save this to my board", ground: Self.lilac, art: .board) { open(.page(KDBoard.page)) }
                }
            }
            part("Done for you") {
                GridRow {
                    KDHelper(title: "Routines", line: "Every weekday at 9 open Slack", symbol: "arrow.triangle.2.circlepath") { open(.page(KDLibrary.routines)) }
                    KDHelper(title: "Reply for me", line: "\\reply friendly", symbol: "arrowshape.turn.up.left", how: "In any chat, type \\reply friendly and press Space. KeyDo reads the chat and writes the answer. Also professional, short, funny, warm or firm.")
                    KDHelper(title: "Read my screen", line: "What is on my screen?", symbol: "eye") { Self.say("read my screen") }
                    KDHelper(title: "Invoice", line: "Make an invoice for Emma", symbol: "doc.text") { Self.say("make an invoice") }
                }
                GridRow {
                    KDHelper(title: "What I know", line: "What do you know about me?", symbol: "brain.head.profile") { Self.say("what do you know about me") }
                    KDHelper(title: "What I did", line: "What did you do today?", symbol: "checklist") { Self.say("what did you do today") }
                    KDHelper(title: "Your apps", line: "Gmail, WhatsApp and more", symbol: "person.2") { open(.page("Accounts")) }
                    KDHelper(title: "Ezyourlife", line: "All the small apps", symbol: "sparkles") { open(.site("https://ezyourlife.com")) }
                }
            }
            KDToolShelf()
            VStack(alignment: .leading, spacing: 18) {
                Button { withAnimation(KDMotion.press) { more.toggle() } } label: {
                    HStack(spacing: 8) { Text("More of KeyDo").font(ZervaFonts.text(16, .bold)); Image(systemName: more ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .bold)) }
                        .foregroundStyle(Butter.cocoa).frame(height: 36).contentShape(Rectangle())
                }
                .buttonStyle(.kdPress)
                if more {
                    HStack(alignment: .top, spacing: 22) {
                        ForEach(KDToolRows.columns, id: \.title) { column in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(column.title).font(ZervaFonts.text(16, .bold)).foregroundStyle(Butter.cocoa).padding(.leading, 10).padding(.bottom, 6)
                                ForEach(column.rows) { row in KDToolLine(row: row, open: open) }
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                    }
                }
            }
        }
    }

    private func part<Rows: View>(_ title: String, @ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(ZervaFonts.display(28)).tracking(-1.1).foregroundStyle(Butter.cocoa)
            Grid(horizontalSpacing: 14, verticalSpacing: 14, content: rows)
        }
    }
}

// MARK: - The big one

@MainActor private struct KDTalkTile: View {
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var still
    private static let heights: [CGFloat] = [18, 34, 58, 30, 72, 44, 88, 52, 76, 36, 62, 28, 46, 20]

    var body: some View {
        Button { KDTalk.shared.toggle() } label: {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Spacer(minLength: 0)
                    Text("Talk to KeyDo").font(ZervaFonts.display(38)).tracking(-1.7).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text("Say it. It gets done.").font(ZervaFonts.text(16, .semibold)).lineLimit(1)
                }
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    ForEach(Array(Self.heights.enumerated()), id: \.offset) { bar in
                        Capsule().fill(Color(red: 0.988, green: 0.467, blue: 0.302)).frame(width: 6, height: hovering && !still ? Self.heights[(bar.offset + 5) % Self.heights.count] : bar.element)
                    }
                }
                .frame(height: 96).frame(maxHeight: .infinity)
            }
            .foregroundStyle(Color.white).padding(22).frame(maxWidth: .infinity, alignment: .leading).frame(height: KDFeature.height)
            .background(Butter.deep, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(hovering ? Color(red: 0.988, green: 0.467, blue: 0.302) : Color.clear, lineWidth: 2)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: hovering)
        .accessibilityLabel("Talk to KeyDo")
    }
}

// MARK: - A tile with a picture of the work

@MainActor private struct KDFeature: View {
    static let height: CGFloat = 212
    enum Art: Equatable { case prints([String], Bool), bars, day, film, twins, post, picture, board }
    var title: String
    var say: String
    var ground: Color
    var art: Art
    var action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var still
    private let ink = Butter.onCoral
    private var on: Bool { hovering && !still }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                picture.frame(maxWidth: .infinity).frame(height: 136).clipped().accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(ZervaFonts.display(22)).tracking(-0.8).lineLimit(1).minimumScaleFactor(0.8)
                    Text("\u{201C}" + say + "\u{201D}").font(ZervaFonts.text(13, .medium)).lineLimit(1)
                }
                .padding(.horizontal, 16).padding(.top, 12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(ground)
            }
            .foregroundStyle(ink).frame(height: Self.height)
            .background(ground).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(hovering ? Butter.cocoa : Color.clear, lineWidth: 2)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }
        .animation(.spring(response: 0.32, dampingFraction: 0.72), value: hovering)
        .help("Say: " + say)
        .accessibilityLabel(title + ". Or say: " + say)
    }

    @ViewBuilder private var picture: some View {
        switch art {
        case .prints(let names, let wide): prints(names, wide)
        case .bars:
            HStack(alignment: .bottom, spacing: 9) {
                ForEach(Array([34, 52, 44, 68, 60, 92].enumerated()), id: \.offset) { bar in
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(bar.offset == 5 ? ink : Color.white).frame(width: 20, height: CGFloat(bar.element) + (on ? CGFloat(bar.offset) * 3 : 0))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 8)
        case .day:
            sheet(150, 104) {
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(0..<3, id: \.self) { row in
                        HStack(spacing: 8) { Circle().fill(row == 0 ? Color(red: 0.988, green: 0.467, blue: 0.302) : ink.opacity(0.22)).frame(width: 12, height: 12); line([86, 62, 74][row]) }
                    }
                }
                .padding(15).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        case .film: frame(ink, 140, 86).overlay { Image(systemName: "scissors").font(.system(size: 21, weight: .semibold)).foregroundStyle(ink).frame(width: 42, height: 42).background(Color.white, in: Circle()).offset(x: on ? 52 : 62, y: 34) }.offset(y: 4)
        case .twins:
            HStack(spacing: on ? 20 : 10) { frame(ink, 58, 98); Image(systemName: "arrow.right").font(.system(size: 17, weight: .bold)).foregroundStyle(ink); frame(Color(red: 0.72, green: 0.25, blue: 0.36), 58, 98) }.offset(y: 4)
        case .post:
            sheet(112, 122) {
                VStack(spacing: 0) {
                    ZStack { Color(red: 0.988, green: 0.467, blue: 0.302); Text("Aa").font(ZervaFonts.display(36)).tracking(-1.5).foregroundStyle(ink) }.frame(height: 88)
                    HStack(spacing: 9) { Image(systemName: on ? "heart.fill" : "heart"); Image(systemName: "bubble.right"); Image(systemName: "paperplane"); Spacer(minLength: 0) }.font(.system(size: 12, weight: .semibold)).foregroundStyle(ink).padding(.horizontal, 10).frame(maxHeight: .infinity)
                }
            }
        case .picture:
            sheet(148, 100) {
                ZStack(alignment: .bottom) {
                    Color(red: 0.99, green: 0.86, blue: 0.62)
                    Circle().fill(Color(red: 0.988, green: 0.467, blue: 0.302)).frame(width: 36, height: 36).offset(x: 30, y: on ? -50 : -40)
                    KDHill(peak: 0.3, high: 0.68).fill(Color(red: 0.18, green: 0.48, blue: 0.36)); KDHill(peak: 0.72, high: 0.5).fill(ink)
                }
            }
        case .board:
            HStack(alignment: .top, spacing: 7) {
                ForEach(Array([[46, 74], [78, 44], [34, 88]].enumerated()), id: \.offset) { column in
                    VStack(spacing: 7) { ForEach(Array(column.element.enumerated()), id: \.offset) { box in RoundedRectangle(cornerRadius: 9, style: .continuous).fill([ink, Color.white, Color(red: 0.988, green: 0.467, blue: 0.302), Color(red: 0.965, green: 0.761, blue: 0.110), Color.white, Color(red: 0.18, green: 0.48, blue: 0.36)][column.offset * 2 + box.offset]).frame(width: 46, height: CGFloat(box.element)) } }
                        .offset(y: on ? CGFloat(column.offset - 1) * -6 : 0)
                }
            }
            .offset(y: 16)
        }
    }

    private func prints(_ names: [String], _ wide: Bool) -> some View {
        let middle = CGFloat(names.count - 1) / 2, size = wide ? CGSize(width: 138, height: 98) : CGSize(width: 88, height: 110)
        return ZStack {
            ForEach(Array(names.enumerated()), id: \.offset) { item in
                if let path = KDCard.folder?.appendingPathComponent("thumbs/\(item.element).jpg").path, let image = EzMeImageCache.load(contentsOfFile: path) {
                    let side = CGFloat(item.offset) - middle
                    Image(nsImage: image).resizable().scaledToFill().frame(width: size.width, height: size.height).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)).shadow(color: .black.opacity(0.26), radius: 6, y: 3)
                        .rotationEffect(.degrees(Double(side) * (on ? 10 : 6))).offset(x: side * (on ? 60 : 50), y: abs(side) * 7 + 12).zIndex(side == 0 || wide && side > 0 ? 1 : 0)
                }
            }
        }
    }
    private func sheet<Inside: View>(_ wide: CGFloat, _ high: CGFloat, @ViewBuilder _ inside: () -> Inside) -> some View {
        inside().frame(width: wide, height: high).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous)).shadow(color: .black.opacity(0.2), radius: 6, y: 3).rotationEffect(.degrees(on ? 0 : -3)).offset(y: 6)
    }
    private func line(_ wide: CGFloat) -> some View { RoundedRectangle(cornerRadius: 3).fill(ink.opacity(0.8)).frame(width: wide, height: 7) }
    private func frame(_ colour: Color, _ wide: CGFloat, _ high: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous).fill(colour).frame(width: wide, height: high).overlay(Image(systemName: "play.fill").font(.system(size: 21)).foregroundStyle(Color.white)).shadow(color: .black.opacity(0.2), radius: 6, y: 3)
    }
}

private struct KDHill: Shape {
    var peak: CGFloat, high: CGFloat
    func path(in box: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: box.minX - box.width * 0.2, y: box.maxY)); path.addLine(to: CGPoint(x: box.minX + box.width * peak, y: box.maxY - box.height * high)); path.addLine(to: CGPoint(x: box.minX + box.width * (peak + 0.55), y: box.maxY)); path.closeSubpath()
        return path
    }
}

// MARK: - A smaller one for what runs by itself

@MainActor private struct KDHelper: View {
    var title: String
    var line: String
    var symbol: String
    var how = ""
    var action: () -> Void = {}
    @State private var hovering = false
    @State private var shown = false

    var body: some View {
        Button { if how.isEmpty { action() } else { shown = true } } label: {
            VStack(alignment: .leading, spacing: 3) {
                Image(systemName: symbol).font(.system(size: 19, weight: .semibold)).frame(height: 26)
                Spacer(minLength: 10)
                Text(title).font(ZervaFonts.text(17, .bold)).tracking(-0.4).lineLimit(1)
                Text(line).font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted).lineLimit(1)
            }
            .foregroundStyle(Butter.cocoa).padding(16).frame(maxWidth: .infinity, alignment: .leading).frame(height: 116)
            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(hovering ? Butter.cocoa : Color.clear, lineWidth: 2)).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).onHover { hovering = $0 }
        .popover(isPresented: $shown, arrowEdge: .bottom) { Text(how).font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true).frame(width: 280, alignment: .leading).padding(16) }
        .accessibilityLabel(title + ". " + line)
    }
}
