// EzMeNavHistory.swift
// Back and Forward for the KeyDo window. Every page you open (Home, My Files, Collections, WishStudio ...) is remembered,
// so a wrong click is one press of Back (or Option-Command-Left arrow) away. Forward undoes Back.
import SwiftUI

@MainActor final class KeyDoNavHistory: ObservableObject {
    static let shared = KeyDoNavHistory()
    @Published private(set) var stack: [String] = []
    @Published private(set) var index = -1
    /// True while Back or Forward is changing the page, so that change is not recorded as a new visit.
    private var moving = false

    var canGoBack: Bool { index > 0 }
    var canGoForward: Bool { index >= 0 && index < stack.count - 1 }
    var backTitle: String { canGoBack ? Self.title(stack[index - 1]) : "" }
    var forwardTitle: String { canGoForward ? Self.title(stack[index + 1]) : "" }

    static func title(_ section: String) -> String {
        switch section {
        case "Dashboard": return "Today"
        case "KeyDo Tools": return "Tools"
        case "My shortcuts": return "Shortcuts"
        case "WishStudio": return "Wish Studio"
        case "AppDesigner": return "App Designer"
        case "AppBuilder": return "AppBuilder"
        default: return section
        }
    }

    func start(_ section: String) { if stack.isEmpty { stack = [section]; index = 0 } }

    /// Called whenever the page changes.
    func visited(_ section: String) {
        if moving { moving = false; return }
        guard index >= 0 else { start(section); return }
        guard stack[index] != section else { return }
        stack = Array(stack[0...index]) + [section]
        if stack.count > 40 { stack.removeFirst(stack.count - 40) }
        index = stack.count - 1
    }

    /// The page to show after stepping, or nil when there is nowhere to go.
    func step(_ delta: Int) -> String? {
        let target = index + delta
        guard stack.indices.contains(target) else { return nil }
        index = target
        moving = true
        return stack[target]
    }
}

/// The two arrows at the left of the top bar.
struct KeyDoBackForward: View {
    @ObservedObject var history: KeyDoNavHistory
    @Binding var section: String

    var body: some View {
        HStack(spacing: 2) {
            arrow("chevron.left", enabled: history.canGoBack, help: history.canGoBack ? "Back to \(history.backTitle) (\u{2325}\u{2318}\u{2190})" : "Nothing to go back to") {
                if let target = history.step(-1) { section = target }
            }
            .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
            arrow("chevron.right", enabled: history.canGoForward, help: history.canGoForward ? "Forward to \(history.forwardTitle) (\u{2325}\u{2318}\u{2192})" : "Nothing to go forward to") {
                if let target = history.step(1) { section = target }
            }
            .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
        }
        .padding(.horizontal, 3)
        .background(Capsule().fill(Butter.cocoa.opacity(0.06)))
    }

    private func arrow(_ symbol: String, enabled: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold))
                .foregroundStyle(Butter.cocoa.opacity(enabled ? 0.9 : 0.3))
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.kdPress).disabled(!enabled).help(help)
        .accessibilityLabel(symbol == "chevron.left" ? "Back" : "Forward")
    }
}
