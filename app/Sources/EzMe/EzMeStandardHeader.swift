// What a page shows on the right of its first line. The name, icon and one-line description are in KDToolHeader.
import SwiftUI

struct KeyDoSlimHeader<Trailing: View>: View {
    var symbol: String
    var title: String
    var subtitle: String
    var eyebrow: String = ""
    @ViewBuilder var trailing: () -> Trailing

    /// The name of the page is already in the line above it, so this shows only what a page puts on the right.
    var body: some View {
        if Trailing.self != EmptyView.self {
            HStack { Spacer(minLength: 0); trailing().font(ZervaFonts.text(13)).foregroundStyle(Butter.inkMuted) }
                .padding(.horizontal, 28).padding(.bottom, 8)
        }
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
    /// Icons and links: charcoal on light surfaces, near white on dark ones. Buttons use coral with charcoal text (`Butter.onCoral`).
    static let coralInk = pair(0x1D2022, 0xE3E6E9)
    /// Secondary text: slate, 7:1 on mist and 8:1 on white.
    static let inkMuted = pair(0x4A5157, 0xAAB1B8)
}
