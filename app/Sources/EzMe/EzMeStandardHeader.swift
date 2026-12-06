// One standard page header for the whole app: a slim line (icon, title, chevron) that opens to show the tip.
// Collapsed by default so pages get the room; the choice is remembered and shared by every page that uses it.
import SwiftUI

struct KeyDoSlimHeader<Trailing: View>: View {
    var symbol: String
    var title: String
    var subtitle: String
    var eyebrow: String = ""
    @ViewBuilder var trailing: () -> Trailing
    @AppStorage("keydoHeaderOpen") private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { withAnimation(.easeInOut(duration: 0.16)) { open.toggle() } } label: {
                HStack(spacing: 10) {
                    Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(Butter.coralInk).frame(width: 22)
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Butter.cocoa)
                    Spacer(minLength: 6)
                    trailing().font(.system(size: 12)).foregroundStyle(Butter.inkMuted)
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Butter.inkMuted)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(open ? "Hide the page tip" : "Show the page tip")
            if open {
                VStack(alignment: .leading, spacing: 2) {
                    if !eyebrow.isEmpty { Text(eyebrow).font(.system(size: 12, weight: .semibold)).tracking(0.9).foregroundStyle(Butter.inkMuted) }
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 32).transition(.opacity)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Butter.cream)
        .overlay(alignment: .bottom) { Rectangle().fill(Butter.cocoa.opacity(0.1)).frame(height: 0.5) }
    }
}

extension KeyDoSlimHeader where Trailing == EmptyView {
    init(symbol: String, title: String, subtitle: String, eyebrow: String = "") {
        self.init(symbol: symbol, title: title, subtitle: subtitle, eyebrow: eyebrow) { EmptyView() }
    }
}

/// Accessible text colours, checked against the butter and cream backgrounds (WCAG AA, 4.5:1 for normal text).
/// The plain `Butter.coral` is only 3:1 on cream, and white on it only 3.5:1, so text and solid buttons use `coralInk`.
extension Butter {
    /// Coral for text, icons and solid fills under white text: about 5.3:1 on cream, 6:1 with white on top.
    static var coralInk: Color { Butter.isDark ? Zerva.accent : Color(red: 0.68, green: 0.24, blue: 0.14) }
    /// Secondary text: dark cocoa at 76%, about 5.5:1 on butter and cream.
    static var inkMuted: Color { Butter.isDark ? Zerva.muted : Color(red: 0.227, green: 0.165, blue: 0.122).opacity(0.76) }
}
