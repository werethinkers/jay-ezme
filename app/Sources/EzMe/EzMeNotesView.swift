// Release notes drawn in KeyDo's own lettering instead of raw markdown: version lines as small headings, each bold
// title as a headline, bullets as real bullets with bold lead-ins. Used by What's new and the update window.
import SwiftUI

struct KeyDoNotesView: View {
    let markdown: String

    private enum Row: Identifiable {
        case version(String), headline(String), bullet(String), text(String)
        var id: String {
            switch self {
            case .version(let s): return "v" + s
            case .headline(let s): return "h" + s
            case .bullet(let s): return "b" + s
            case .text(let s): return "t" + s
            }
        }
    }

    private var rows: [Row] {
        var out: [Row] = []
        for raw in markdown.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("# ") { out.append(.version(String(line.dropFirst(2)))) }
            else if line.hasPrefix("**"), line.hasSuffix("**"), line.count > 4, !line.dropFirst(2).dropLast(2).contains("**") { out.append(.headline(String(line.dropFirst(2).dropLast(2)))) }
            else if line.hasPrefix("- ") { out.append(.bullet(String(line.dropFirst(2)))) }
            else { out.append(.text(line)) }
        }
        return out
    }

    private func inline(_ s: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: s, options: options)) ?? AttributedString(s)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows) { row in
                switch row {
                case .version(let s):
                    Text(s).font(ZervaFonts.text(13, .semibold)).foregroundStyle(Butter.inkMuted).padding(.top, 6)
                case .headline(let s):
                    Text(s).font(ZervaFonts.display(18)).tracking(-0.3).foregroundStyle(Butter.cocoa).padding(.top, 10)
                case .bullet(let s):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(Butter.coral).frame(width: 5, height: 5).offset(y: -2)
                        Text(inline(s)).font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                    }
                case .text(let s):
                    Text(inline(s)).font(ZervaFonts.text(14)).foregroundStyle(Butter.cocoa).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }
}

/// The KeyDo mark with the name, for window and sheet headers so the brand is on every surface.
struct KeyDoBrandMark: View {
    var height: CGFloat = 26
    var body: some View {
        Group {
            if let logo = ezMeBrandImage() {
                Image(nsImage: logo).resizable().scaledToFit().frame(height: height)
            } else {
                Text("KeyDo").font(ZervaFonts.display(height * 0.8)).foregroundStyle(Butter.cocoa)
            }
        }
    }
}

/// One look for every window, sheet and popup: Inter at a comfortable size, the forest-green accent, light or dark as set.
struct KeyDoThemed: ViewModifier {
    @AppStorage(Butter.darkKey) private var dark = false
    func body(content: Content) -> some View {
        content
            .font(ZervaFonts.text(14))
            .tint(Butter.coralInk)
            .groupBoxStyle(KDBoxStyle())
            .buttonStyle(.kdBordered)
            .foregroundStyle(Butter.cocoa)
            .environment(\.colorScheme, dark ? .dark : .light)
    }
}
extension View { func keyDoThemed() -> some View { modifier(KeyDoThemed()) } }
