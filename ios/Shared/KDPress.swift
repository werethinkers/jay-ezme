import SwiftUI
import UIKit

/// The press feel of every KeyDo button on iPhone, the same idea as on the Mac: the button sinks and squashes while a
/// finger is on it, springs back with a bounce, and (in the app) gives a light tap. Reduce Motion turns the movement off.
struct KDPressStyle: ButtonStyle {
    var scale: CGFloat = 0.92
    /// The keyboard keeps its own feedback, so it passes false.
    var haptic = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(reduceMotion ? nil : Animation.spring(response: 0.3, dampingFraction: 0.45), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && haptic { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            }
    }
}

/// A filled coral button with dark text (the brand rule: text on coral is charcoal) that presses like the rest.
struct KDProminentStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ZervaFonts.text(16, .bold))
            .foregroundColor(Butter.onCoral)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Butter.coral))
            .opacity(enabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .brightness(configuration.isPressed ? -0.08 : 0)
            .animation(reduceMotion ? nil : Animation.spring(response: 0.3, dampingFraction: 0.45), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            }
    }
}
