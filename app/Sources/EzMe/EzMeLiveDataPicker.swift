// Live data picker for WishStudio: a clean KeyDo panel instead of a nested menu.
// Every row is one big button. Pressing it adds the live value (today's date, time, weather ...) to the canvas.
// The date and time rows show their value right now, so the person sees what will appear.
import SwiftUI
import AppKit

struct LiveDataButton<Label: View>: View {
    var onPick: (DesignFunction) -> Void
    @ViewBuilder var label: () -> Label
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: { label() }
            .buttonStyle(.kdPress)
            .popover(isPresented: $open, arrowEdge: .bottom) {
                LiveDataPanel { item in
                    open = false
                    onPick(item)
                }
            }
    }
}

struct LiveDataPanel: View {
    var onPick: (DesignFunction) -> Void
    @State private var group = DesignFunction.groups.first?.title ?? ""

    private var current: DesignFunction.FunctionGroup? {
        DesignFunction.groups.first { $0.title == group } ?? DesignFunction.groups.first
    }

    /// What the value is right now, for the values that need no internet.
    private func preview(_ item: DesignFunction) -> String {
        let token = item.token
        let needsPlace = ["CITY", "PLACE", "AREA", "PLACENAME", "REGION", "COUNTRY", "COORDS", "TEMPERATURE", "WEATHER", "HUMIDITY", "WIND", "SUNRISE", "SUNSET", "UV", "AQI", "RATE", "CRYPTO", "QUOTE"]
        if needsPlace.contains(where: { token.uppercased().contains("{=" + $0) }) { return "Fills in when the card is made" }
        let shown = WishFormula.render(token, context: WishContext())
        return shown == token ? "" : shown
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Live data").font(ZervaFonts.text(15, .semibold)).foregroundStyle(Butter.cocoa)
                Text("Pick one. It is added to the card and updates by itself.").font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(DesignFunction.groups) { entry in
                        Button { group = entry.title } label: {
                            Label(entry.title, systemImage: entry.symbol).font(ZervaFonts.text(12, .semibold)).lineLimit(1).fixedSize()
                                .foregroundStyle(group == entry.title ? Butter.chosenInk : Butter.cocoa)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Capsule().fill(group == entry.title ? Butter.chosen : Butter.tile))
                        }.buttonStyle(.kdPress)
                    }
                }
            }
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(current?.items ?? []) { item in
                        Button { onPick(item) } label: {
                            HStack(spacing: 8) {
                                Text(item.title).font(ZervaFonts.text(13.5, .semibold)).foregroundStyle(Butter.cocoa)
                                Spacer(minLength: 8)
                                let value = preview(item)
                                if !value.isEmpty { Text(value).font(ZervaFonts.text(12)).foregroundStyle(Butter.inkMuted).lineLimit(1) }
                                Image(systemName: "plus.circle.fill").foregroundStyle(Butter.burnt)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Butter.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.honey, lineWidth: 1))
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }.buttonStyle(.kdPress)
                    }
                }
            }.frame(height: 270)
        }
        .padding(14).frame(width: 420)
        .background(Butter.cream)
    }
}

/// Watches the Fn key alone (press and release, no other key) and shows or hides the voice bar in WishStudio.
/// Fn with another key (Fn + Space for voice, Fn + arrows) does not count. It only reads key flags.
@MainActor final class WishFnBar: ObservableObject {
    @Published var shown = false
    private var monitor: Any?
    private var fnDown = false
    private var other = false

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown { self.other = true; return event }
            let fn = event.modifierFlags.contains(.function)
            if fn && !self.fnDown { self.fnDown = true; self.other = false }
            else if !fn && self.fnDown {
                self.fnDown = false
                if !self.other { withAnimation(.easeInOut(duration: 0.18)) { self.shown.toggle() } }
            }
            return event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil; fnDown = false
    }
}
