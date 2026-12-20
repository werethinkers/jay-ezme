import SwiftUI
import AppKit

// MARK: - KeyDo micro-interactions
//
// One small kit of tactile motion used on every page and tab. Ten patterns:
//  1. Toggle squash        KDSwitchToggleStyle   (.toggleStyle(.kdSwitch))
//  2. Hold to confirm      KDHoldToConfirmButton
//  3. Magnetic button      .kdMagnetic()
//  4. Tab pill glide       matchedGeometryEffect in the top bar and the My Database tabs (see KDMotion.glide)
//  5. Skeleton handoff     KDSkeletonRows, .kdShimmer(), .kdSkeleton(isLoading)
//  6. Button to progress   KDProgressButton
//  7. Origin-aware menu    .kdGrowIn(anchor:)
//  8. Search expand        MerlinBar focus grow (EzMeButter.swift)
//  9. Velocity tilt        KDTiltSlider
// 10. Liquid heart         KDHeartButton
//
// Everything respects System Settings > Accessibility > Display > Reduce motion: with it on, nothing scales,
// glides or shimmers, and controls only change state. Nothing here touches the key tap, the popup or voice.

enum KDMotion {
    /// A quick, slightly bouncy spring for presses and pops.
    static let press = Animation.spring(response: 0.22, dampingFraction: 0.7)
    static let pop = Animation.spring(response: 0.28, dampingFraction: 0.5)
    /// A calm spring for things that travel (tab pill, menus, search).
    static let glide = Animation.spring(response: 0.42, dampingFraction: 0.78)
}

// MARK: - Press squash (every button)

struct KDSquash: ViewModifier {
    var pressed: Bool
    var scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .scaleEffect(pressed && !reduceMotion ? scale : 1)
            .animation(reduceMotion ? nil : KDMotion.press, value: pressed)
    }
}

extension View {
    /// Squashes the view a little while it is pressed. Use it at the end of a custom ButtonStyle's makeBody.
    func kdSquash(_ pressed: Bool, scale: CGFloat = 0.96) -> some View { modifier(KDSquash(pressed: pressed, scale: scale)) }
}

// MARK: - 3. Magnetic button

/// The view drifts a little toward the pointer while it hovers over it, then settles back.
struct KDMagnetic: ViewModifier {
    var pull: CGFloat
    var limit: CGFloat
    @State private var offset = CGSize.zero
    @State private var size = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func clamp(_ v: CGFloat) -> CGFloat { max(-limit, min(limit, v)) }

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { size = proxy.size }
                        .onChange(of: proxy.size) { _, new in size = new }
                }
            )
            .offset(reduceMotion ? .zero : offset)
            .onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    let dx = clamp((point.x - size.width / 2) * pull)
                    let dy = clamp((point.y - size.height / 2) * pull)
                    withAnimation(.interactiveSpring(response: 0.25, dampingFraction: 0.72)) { offset = CGSize(width: dx, height: dy) }
                case .ended:
                    withAnimation(KDMotion.glide) { offset = .zero }
                }
            }
    }
}

extension View {
    func kdMagnetic(pull: CGFloat = 0.14, limit: CGFloat = 5) -> some View { modifier(KDMagnetic(pull: pull, limit: limit)) }
}

// MARK: - 1. Toggle squash

/// A switch whose thumb squashes wider while you press it, then springs to the other side.
struct KDSwitchToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        KDSwitchRow(configuration: configuration)
    }
}

extension ToggleStyle where Self == KDSwitchToggleStyle {
    static var kdSwitch: KDSwitchToggleStyle { KDSwitchToggleStyle() }
}

private struct KDSwitchRow: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var controlSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var pressed = false

    var body: some View {
        let on = configuration.isOn
        let small = controlSize == .small || controlSize == .mini
        let trackW: CGFloat = small ? 30 : 38
        let trackH: CGFloat = small ? 18 : 22
        let inset: CGFloat = 2
        let thumb = trackH - inset * 2
        let thumbW = pressed && !reduceMotion ? thumb + (small ? 5 : 7) : thumb
        HStack(spacing: 8) {
            configuration.label
            ZStack(alignment: on ? .trailing : .leading) {
                Capsule().fill(on ? Butter.coral : Butter.honey)
                Capsule().stroke(Butter.cocoa.opacity(on ? 0 : 0.18), lineWidth: 1)
                Capsule().fill(Color.white)
                    .frame(width: thumbW, height: thumb)
                    .shadow(color: Color.black.opacity(0.22), radius: 1.5, y: 1)
                    .padding(inset)
            }
            .frame(width: trackW, height: trackH)
            .animation(reduceMotion ? nil : KDMotion.pop, value: on)
            .animation(reduceMotion ? nil : KDMotion.press, value: pressed)
            .contentShape(Capsule())
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .updating($pressed) { _, state, _ in state = true }
            )
            .onTapGesture { configuration.isOn.toggle() }
        }
        .opacity(enabled ? 1 : 0.5)
        .allowsHitTesting(enabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityAction { configuration.isOn.toggle() }
    }
}

// MARK: - 2. Hold to confirm

/// A button for something that cannot be undone. Press and hold: a fill runs across it, and the action happens only
/// when the fill reaches the end. Letting go early cancels. Screen readers get a normal activate action.
struct KDHoldToConfirmButton: View {
    var title: String
    var systemImage: String? = nil
    var seconds: Double = 1.0
    var tint: Color = Color.red
    var action: () -> Void

    @State private var progress: CGFloat = 0
    @State private var holding = false
    @State private var fired = false
    @State private var pending: DispatchWorkItem?

    private var label: String { fired ? "Done" : (holding ? "Keep holding…" : title) }

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage { Image(systemName: fired ? "checkmark" : systemImage) }
            Text(label)
        }
        .font(ZervaFonts.text(13, .semibold))
        .foregroundStyle(Butter.cocoa)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(alignment: .leading) {
            GeometryReader { proxy in
                Rectangle().fill(tint.opacity(0.35)).frame(width: proxy.size.width * progress)
            }
        }
        .background(Butter.surface)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(tint.opacity(holding ? 0.9 : 0.5), lineWidth: 1.5))
        .kdSquash(holding && !fired, scale: 0.97)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in begin() }
                .onEnded { _ in cancel() }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint("Press and hold to confirm")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }

    private func begin() {
        guard !holding, !fired else { return }
        holding = true
        withAnimation(.linear(duration: seconds)) { progress = 1 }
        let work = DispatchWorkItem {
            fired = true
            holding = false
            action()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                fired = false
                withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
            }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func cancel() {
        guard !fired else { return }
        pending?.cancel()
        pending = nil
        holding = false
        withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
    }
}

// MARK: - 6. Button to progress

/// A button that becomes its own progress bar: it fills to 100% while work runs, then shows a tick.
/// `progress` is nil when idle, 0...1 while working and 1 when finished.
struct KDProgressButton: View {
    var title: String
    var workingTitle: String = "Working…"
    var doneTitle: String = "Done"
    var progress: Double?
    var action: () -> Void

    private var value: CGFloat { CGFloat(max(0, min(1, progress ?? 0))) }
    private var working: Bool { (progress ?? 1) < 1 }
    private var finished: Bool { (progress ?? 0) >= 1 }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if finished { Image(systemName: "checkmark").transition(.scale.combined(with: .opacity)) }
                Text(finished ? doneTitle : (working ? "\(workingTitle) \(Int(value * 100))%" : title))
            }
            .font(ZervaFonts.text(13, .semibold))
            // Text on coral is charcoal (brand rule); on the finished green it is white in the light look and charcoal in the dark look.
            .foregroundStyle(finished && !Butter.isDark ? Color.white : Color(red: 0.12, green: 0.12, blue: 0.13))
            .padding(.horizontal, 18).padding(.vertical, 9)
            .background(alignment: .leading) {
                GeometryReader { proxy in
                    Rectangle().fill(finished ? Butter.leaf : Butter.coral).frame(width: proxy.size.width * value)
                }
            }
            .background(Butter.surface)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(finished ? Butter.leaf : Butter.coral, lineWidth: 1.5))
            .animation(.easeOut(duration: 0.3), value: value)
            .animation(KDMotion.pop, value: finished)
        }
        .buttonStyle(.kdPress)
        .disabled(working)
        .accessibilityValue(working ? "\(Int(value * 100)) percent" : "")
    }
}

// MARK: - 5. Skeleton handoff

struct KDShimmer: ViewModifier {
    @State private var phase: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay(
            GeometryReader { proxy in
                LinearGradient(colors: [Color.clear, Color.white.opacity(0.45), Color.clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: proxy.size.width * 0.6)
                    .offset(x: -proxy.size.width * 0.6 + phase * proxy.size.width * 1.6)
            }
            .allowsHitTesting(false)
        )
        .clipped()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 }
        }
    }
}

extension View {
    /// A soft light that sweeps across the view. Use it on placeholder shapes while content loads.
    func kdShimmer() -> some View { modifier(KDShimmer()) }

    /// Shows grey placeholder rows while `loading`, then fades the real content in.
    func kdSkeleton(_ loading: Bool, rows: Int = 3) -> some View {
        ZStack(alignment: .top) {
            if loading {
                KDSkeletonRows(count: rows).transition(.opacity)
            } else {
                self.transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: loading)
    }
}

/// Placeholder rows that stand in for a list while it loads.
struct KDSkeletonRows: View {
    var count: Int = 3
    private let widths: [CGFloat] = [0.92, 0.7, 0.82, 0.6, 0.76]

    var body: some View {
        GeometryReader { proxy in
            VStack(alignment: .leading, spacing: 10) {
                ForEach(0..<max(1, count), id: \.self) { i in
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Butter.honey.opacity(0.55))
                        .frame(width: proxy.size.width * widths[i % widths.count], height: 18)
                        .kdShimmer()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: CGFloat(max(1, count)) * 28)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

// MARK: - 7. Origin-aware menu

/// Grows the view out of the point it was opened from (the top of a menu drops from the button above it).
struct KDGrowIn: ViewModifier {
    var anchor: UnitPoint
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown || reduceMotion ? 1 : 0.92, anchor: anchor)
            .opacity(shown || reduceMotion ? 1 : 0)
            .onAppear { withAnimation(KDMotion.glide) { shown = true } }
    }
}

extension View {
    func kdGrowIn(anchor: UnitPoint = .top) -> some View { modifier(KDGrowIn(anchor: anchor)) }
}

// MARK: - 10. Liquid heart

/// A favourite heart: the red "liquid" rises inside the outline, the heart pops, and a ring ripples out.
struct KDHeartButton: View {
    var isOn: Bool
    var size: CGFloat = 14
    var inactive: Color = Color.secondary
    /// Draws the soft round backing used on picture thumbnails.
    var padded = false
    var action: () -> Void

    @State private var bump = false
    @State private var ringVisible = false
    @State private var ring = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            action()
            guard !reduceMotion else { return }
            withAnimation(KDMotion.pop) { bump = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { withAnimation(KDMotion.pop) { bump = false } }
            if !isOn { playRing() }
        } label: {
            ZStack {
                Image(systemName: "heart").font(.system(size: size, weight: .semibold)).foregroundStyle(inactive)
                Image(systemName: "heart.fill").font(.system(size: size, weight: .semibold)).foregroundStyle(Color.red)
                    .mask(alignment: .bottom) {
                        Rectangle().frame(height: isOn ? size * 1.5 : 0)
                    }
                    .animation(reduceMotion ? nil : Animation.easeOut(duration: 0.4), value: isOn)
                if ringVisible {
                    Circle().stroke(Color.red, lineWidth: 2)
                        .frame(width: size * 1.4, height: size * 1.4)
                        .scaleEffect(ring ? 1.9 : 0.6)
                        .opacity(ring ? 0 : 0.8)
                        .allowsHitTesting(false)
                }
            }
            .scaleEffect(bump ? 1.28 : 1)
            .padding(padded ? 6 : 0)
            .background { if padded { Circle().fill(.ultraThinMaterial) } }
        }
        .buttonStyle(.kdPress)
        .accessibilityLabel(isOn ? "Remove from favourites" : "Add to favourites")
    }

    private func playRing() {
        ringVisible = true
        ring = false
        DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.5)) { ring = true } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { ringVisible = false }
    }
}

// MARK: - 9. Velocity tilt

/// A slider whose value bubble tilts with how fast you drag, and levels out when you slow down or let go.
struct KDTiltSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...100
    var format: (Double) -> String = { String(Int($0.rounded())) }

    @State private var tilt: Double = 0
    @State private var dragging = false
    @State private var lastX: CGFloat = 0
    @State private var lastTime = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let thumb: CGFloat = 20

    var body: some View {
        GeometryReader { proxy in
            let span = max(1, proxy.size.width - thumb)
            let fraction = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            let x = max(0, min(1, fraction)) * span
            ZStack(alignment: .leading) {
                Capsule().fill(Butter.honey).frame(height: 6)
                Capsule().fill(Butter.coral).frame(width: x + thumb / 2, height: 6)
                Circle().fill(Color.white).frame(width: thumb, height: thumb)
                    .shadow(color: Color.black.opacity(0.25), radius: 2, y: 1)
                    .scaleEffect(dragging && !reduceMotion ? 1.15 : 1)
                    .offset(x: x)
                Text(format(value))
                    .font(ZervaFonts.text(12, .bold))
                    .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.13))
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Butter.coral, in: Capsule())
                    .rotationEffect(.degrees(reduceMotion ? 0 : tilt), anchor: .bottom)
                    .offset(x: x + thumb / 2 - 18, y: -26)
                    .opacity(dragging ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .frame(height: 44, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let now = Date()
                        if !dragging {
                            lastX = drag.location.x
                            lastTime = now
                            withAnimation(KDMotion.press) { dragging = true }
                        }
                        let f = Double(max(0, min(1, (drag.location.x - thumb / 2) / span)))
                        value = range.lowerBound + f * (range.upperBound - range.lowerBound)
                        let dt = max(0.016, now.timeIntervalSince(lastTime))
                        let speed = Double(drag.location.x - lastX) / dt
                        lastX = drag.location.x
                        lastTime = now
                        withAnimation(.interactiveSpring(response: 0.2, dampingFraction: 0.6)) {
                            tilt = max(-20, min(20, speed / 60))
                        }
                    }
                    .onEnded { _ in
                        withAnimation(KDMotion.pop) { tilt = 0; dragging = false }
                    }
            )
        }
        .frame(height: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { direction in
            let step = (range.upperBound - range.lowerBound) / 20
            switch direction {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            @unknown default: break
            }
        }
    }
}

// MARK: - Every button answers back

enum KDButtonChrome { case none, bordered, prominent }

/// One look and one feel for every button in KeyDo. These are real ButtonStyles that draw the button themselves
/// (the system's bordered buttons handle the mouse on their own, so a gesture around them never sees the press).
/// While the mouse is down the button sinks and squashes, on release it springs back with a bounce and a coral ripple
/// runs round it (bordered and prominent ones), the trackpad gives a small tap, and if the click put something on the
/// clipboard a green tick pops on the button. Reduce motion turns the movement off.
///   .kdPress      icon, pill, row and card buttons with a look of their own (was .plain)
///   .kdBorderless small icon-style buttons (was .borderless)
///   .kdBordered   cream button with a thin outline (was .bordered)
///   .kdProminent  filled with the tint colour (was .borderedProminent)
struct KDButtonStyle: ButtonStyle {
    var chrome: KDButtonChrome
    var scale: CGFloat = 0.94
    func makeBody(configuration: Configuration) -> some View {
        KDButtonBody(configuration: configuration, chrome: chrome, scale: scale)
    }
}

extension ButtonStyle where Self == KDButtonStyle {
    static var kdPress: KDButtonStyle { KDButtonStyle(chrome: .none, scale: 0.92) }
    static var kdBorderless: KDButtonStyle { KDButtonStyle(chrome: .none, scale: 0.84) }
    static var kdBordered: KDButtonStyle { KDButtonStyle(chrome: .bordered) }
    static var kdProminent: KDButtonStyle { KDButtonStyle(chrome: .prominent) }
}

private struct KDButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let chrome: KDButtonChrome
    let scale: CGFloat
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var controlSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rippleOn = false
    @State private var rippleGrown = false
    @State private var copied = false
    @State private var pasteCount = 0

    /// Text size, side padding, top padding and corner radius for the control size in force.
    private var metrics: (font: CGFloat, h: CGFloat, v: CGFloat, r: CGFloat) {
        switch controlSize {
        case .mini: return (10.5, 8, 3, 6)
        case .small: return (12, 10, 4, 7)
        case .large: return (15, 18, 9, 10)
        default: return (13, 14, 6, 8)
        }
    }

    var body: some View {
        let pressed = configuration.isPressed
        let down = pressed && !reduceMotion
        styledLabel
            .scaleEffect(down ? scale : 1)
            .offset(y: down && chrome != .none ? 1 : 0)
            .brightness(down && chrome == .prominent ? -0.1 : 0)
            .opacity(enabled ? (pressed && chrome == .none ? 0.78 : 1) : 0.45)
            .animation(reduceMotion ? nil : Animation.spring(response: 0.3, dampingFraction: 0.45), value: pressed)
            .overlay { ripple }
            .overlay(alignment: .topTrailing) { tick }
            .onChange(of: pressed) { old, new in
                if new { pressDown() } else if old { released() }
            }
    }

    @ViewBuilder private var styledLabel: some View {
        let m = metrics
        let destructive = configuration.role == .destructive
        switch chrome {
        case .none:
            configuration.label
        case .bordered:
            configuration.label
                .font(ZervaFonts.text(m.font, .semibold))
                .foregroundStyle(destructive ? Color.red : Butter.cocoa)
                .padding(.horizontal, m.h).padding(.vertical, m.v)
                .background(RoundedRectangle(cornerRadius: m.r, style: .continuous).fill(Butter.surface))
                .overlay(RoundedRectangle(cornerRadius: m.r, style: .continuous).stroke(Butter.cocoa.opacity(0.2), lineWidth: 1))
                .shadow(color: Color.black.opacity(configuration.isPressed ? 0 : 0.1), radius: 1.5, y: 1)
        case .prominent:
            configuration.label
                .font(ZervaFonts.text(m.font, .semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, m.h).padding(.vertical, m.v)
                .background(RoundedRectangle(cornerRadius: m.r, style: .continuous).fill(destructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(TintShapeStyle())))
                .shadow(color: Color.black.opacity(configuration.isPressed ? 0 : 0.18), radius: 2, y: 1)
        }
    }

    @ViewBuilder private var ripple: some View {
        if rippleOn && chrome != .none {
            RoundedRectangle(cornerRadius: metrics.r, style: .continuous)
                .stroke(Butter.coral, lineWidth: 2.5)
                .scaleEffect(rippleGrown ? 1.25 : 1)
                .opacity(rippleGrown ? 0 : 0.9)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private var tick: some View {
        if copied {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(Butter.leaf)
                .background(Circle().fill(Color.white).padding(2))
                .offset(x: 7, y: -7)
                .transition(.scale.combined(with: .opacity))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Runs when the mouse goes down: remembers the clipboard counter and taps the trackpad. Nothing slow, no keys.
    private func pressDown() {
        guard enabled else { return }
        pasteCount = NSPasteboard.general.changeCount
        if chrome != .none && !reduceMotion {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    /// Runs when the mouse is lifted: ripple, and a green tick if the click copied something.
    private func released() {
        guard enabled else { return }
        if chrome != .none && !reduceMotion {
            rippleOn = true
            rippleGrown = false
            DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.5)) { rippleGrown = true } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { rippleOn = false }
        }
        let before = pasteCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            guard NSPasteboard.general.changeCount != before else { return }
            withAnimation(KDMotion.pop) { copied = true }
            AccessibilityNotification.Announcement("Copied").post()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { withAnimation(.easeOut(duration: 0.25)) { copied = false } }
        }
    }
}

// MARK: - Idle, working, done (Pay, then Paid)

/// A button that answers for itself: it shows a spinner while its work runs, then turns green with a tick
/// ("Pay" becomes "Paid"), or red with a cross if the work reports failure, and goes back to normal after a moment.
struct KDConfirmButton: View {
    var title: String
    var workingTitle: String = "Working…"
    var doneTitle: String = "Done"
    var failedTitle: String = "Try again"
    var resetAfter: Double = 1.8
    /// Return true when the work succeeded.
    var perform: () async -> Bool

    private enum Phase { case idle, working, done, failed }
    @State private var phase: Phase = .idle

    private var fill: Color {
        switch phase {
        case .idle, .working: return Butter.coral
        case .done: return Butter.leaf
        case .failed: return Butter.rose
        }
    }
    private var textColor: Color {
        if !Butter.isDark && (phase == .done || phase == .failed) { return Color.white }
        return Color(red: 0.12, green: 0.12, blue: 0.13)
    }
    private var label: String {
        switch phase {
        case .idle: return title
        case .working: return workingTitle
        case .done: return doneTitle
        case .failed: return failedTitle
        }
    }

    var body: some View {
        Button {
            guard phase == .idle else { return }
            phase = .working
            Task { @MainActor in
                let ok = await perform()
                withAnimation(KDMotion.pop) { phase = ok ? .done : .failed }
                try? await Task.sleep(nanoseconds: UInt64(resetAfter * 1_000_000_000))
                withAnimation(KDMotion.glide) { phase = .idle }
            }
        } label: {
            HStack(spacing: 6) {
                switch phase {
                case .idle: EmptyView()
                case .working: ProgressView().controlSize(.small)
                case .done: Image(systemName: "checkmark").transition(.scale.combined(with: .opacity))
                case .failed: Image(systemName: "xmark").transition(.scale.combined(with: .opacity))
                }
                Text(label)
            }
            .font(ZervaFonts.text(13, .semibold))
            .foregroundStyle(textColor)
            .padding(.horizontal, 18).padding(.vertical, 9)
            .background(fill, in: Capsule())
            .animation(.easeInOut(duration: 0.25), value: phase)
        }
        .buttonStyle(.kdPress)
        .disabled(phase == .working)
        .accessibilityLabel(label)
    }
}

// MARK: - Segmented choice with a sliding pill (Week | Month)

/// A segmented choice whose highlight slides to the chosen option instead of jumping.
struct KDSegmentedPicker<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [(value: Value, title: String)]
    @Namespace private var pillNS

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let option = options[i]
                let chosen = selection == option.value
                Button {
                    withAnimation(KDMotion.glide) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(ZervaFonts.text(12, .semibold))
                        .foregroundStyle(Butter.cocoa.opacity(chosen ? 1 : 0.68))
                        .padding(.horizontal, 14).padding(.vertical, 5)
                        .background {
                            if chosen {
                                Capsule().fill(Butter.surface)
                                    .shadow(color: Color.black.opacity(0.12), radius: 2, y: 1)
                                    .matchedGeometryEffect(id: "kdSegmentPill", in: pillNS)
                            }
                        }
                }
                .buttonStyle(.kdPress)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(Butter.honey.opacity(0.6)))
        .accessibilityElement(children: .contain)
    }
}

extension View {
    /// Numbers roll to their new value instead of swapping. Pass the value the text shows.
    func kdNumberMorph<V: Equatable>(_ value: V) -> some View {
        self.contentTransition(.numericText()).animation(KDMotion.glide, value: value)
    }
}
