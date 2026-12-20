import SwiftUI

// KeyDo motion kit, part 2: the pieces that make tabs, segmented controls, sliders, search and pages
// visibly move. Nothing here touches the key tap, the popup or voice.

// MARK: - Tab Pill Glide: segmented control with a sliding pill

struct KDSegmentOption<Value: Hashable> {
    var value: Value
    var title: String
    var icon: String? = nil
}

/// Replaces the grey native segmented picker. The highlight pill slides to the chosen segment.
struct KDSegmentedPicker<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [KDSegmentOption<Value>]
    var label: String = ""
    @Namespace private var pillNS
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(selection: Binding<Value>, options: [KDSegmentOption<Value>], label: String = "") {
        self._selection = selection
        self.options = options
        self.label = label
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                segment(options[i])
            }
        }
        .padding(3)
        .background(Capsule().fill(Butter.honey.opacity(0.6)))
        .overlay(Capsule().stroke(Butter.cocoa.opacity(0.10), lineWidth: 0.5))
        .fixedSize()
        .opacity(enabled ? 1 : 0.5)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    @ViewBuilder private func segment(_ option: KDSegmentOption<Value>) -> some View {
        let chosen = selection == option.value
        Button {
            if reduceMotion { selection = option.value } else { withAnimation(KDMotion.glide) { selection = option.value } }
        } label: {
            HStack(spacing: 5) {
                if let icon = option.icon {
                    Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                }
                if !option.title.isEmpty {
                    Text(option.title).font(ZervaFonts.text(12, .semibold)).lineLimit(1)
                }
            }
            .foregroundStyle(Butter.cocoa.opacity(chosen ? 1 : 0.7))
            .padding(.horizontal, option.title.isEmpty ? 11 : 14).padding(.vertical, 5)
            .background {
                if chosen {
                    Capsule().fill(Butter.surface)
                        .overlay(Capsule().stroke(Butter.coral.opacity(0.55), lineWidth: 1))
                        .shadow(color: Color.black.opacity(0.14), radius: 2.5, y: 1)
                        .matchedGeometryEffect(id: "kdSegmentPill", in: pillNS)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.kdPress)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

// MARK: - Velocity Tilt: a slider whose tooltip leans with how fast you drag

/// Drop-in for `Slider(value:in:step:onEditingChanged:)`.
struct KDSlider<V: BinaryFloatingPoint>: View where V.Stride: BinaryFloatingPoint {
    @Binding var value: V
    let range: ClosedRange<V>
    let step: V.Stride?
    let onEditingChanged: (Bool) -> Void

    @State private var dragging = false
    @State private var tilt: Double = 0
    @State private var lastX: CGFloat = 0
    @State private var lastTime = Date()
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let thumb: CGFloat = 18

    init(value: Binding<V>, in range: ClosedRange<V>, step: V.Stride? = nil, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self._value = value
        self.range = range
        self.step = step
        self.onEditingChanged = onEditingChanged
    }

    private var lo: Double { Double(range.lowerBound) }
    private var hi: Double { Double(range.upperBound) }

    private func text(_ v: Double) -> String {
        let span = hi - lo
        var decimals = span >= 20 ? 0 : (span >= 2 ? 1 : 2)
        if let s = step {
            let d = Double(s)
            decimals = d >= 1 ? 0 : (d >= 0.1 ? 1 : 2)
        }
        return String(format: "%.\(decimals)f", v)
    }

    private func set(_ fraction: Double) {
        var v = lo + max(0, min(1, fraction)) * (hi - lo)
        if let s = step {
            let d = Double(s)
            if d > 0 { v = lo + ((v - lo) / d).rounded() * d }
        }
        v = max(lo, min(hi, v))
        value = V(v)
    }

    var body: some View {
        GeometryReader { proxy in
            let span = max(1, proxy.size.width - thumb)
            let current = Double(value)
            let fraction = hi > lo ? CGFloat(max(0, min(1, (current - lo) / (hi - lo)))) : 0
            let x = fraction * span
            ZStack(alignment: .leading) {
                Capsule().fill(Butter.honey).frame(height: 5)
                Capsule().fill(Butter.coral).frame(width: x + thumb / 2, height: 5)
                Circle().fill(Color.white)
                    .overlay(Circle().stroke(Butter.coral, lineWidth: 2))
                    .frame(width: thumb, height: thumb)
                    .shadow(color: Color.black.opacity(0.25), radius: 2, y: 1)
                    .scaleEffect(dragging && !reduceMotion ? 1.18 : 1)
                    .offset(x: x)
                Text(text(current))
                    .font(ZervaFonts.text(11, .bold))
                    .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.13))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Butter.coral, in: Capsule())
                    .fixedSize()
                    .rotationEffect(.degrees(reduceMotion ? 0 : tilt), anchor: .bottom)
                    .offset(x: x + thumb / 2 - 14, y: -24)
                    .opacity(dragging ? 1 : 0)
                    .scaleEffect(dragging ? 1 : 0.6, anchor: .bottom)
                    .allowsHitTesting(false)
            }
            .frame(height: 22, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let now = Date()
                        if !dragging {
                            lastX = drag.location.x
                            lastTime = now
                            onEditingChanged(true)
                            withAnimation(KDMotion.press) { dragging = true }
                        }
                        set(Double((drag.location.x - thumb / 2) / span))
                        let dt = max(0.016, now.timeIntervalSince(lastTime))
                        let speed = Double(drag.location.x - lastX) / dt
                        lastX = drag.location.x
                        lastTime = now
                        if !reduceMotion {
                            withAnimation(.interactiveSpring(response: 0.2, dampingFraction: 0.6)) {
                                tilt = max(-22, min(22, speed / 55))
                            }
                        }
                    }
                    .onEnded { _ in
                        onEditingChanged(false)
                        withAnimation(KDMotion.pop) { tilt = 0; dragging = false }
                    }
            )
        }
        .frame(height: 22)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityRepresentation { Slider(value: $value, in: range) }
    }
}

// MARK: - Page entrance and hover lift

/// A page rises and fades in when it appears.
struct KDPageIn: ViewModifier {
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 12)
            .scaleEffect(shown || reduceMotion ? 1 : 0.985, anchor: .top)
            .onAppear {
                if reduceMotion { shown = true } else { withAnimation(Animation.spring(response: 0.42, dampingFraction: 0.86)) { shown = true } }
            }
    }
}

/// A card or row lifts a little under the pointer.
struct KDHoverLift: ViewModifier {
    var amount: CGFloat = 1.012
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(hovering && !reduceMotion ? amount : 1)
            .shadow(color: Color.black.opacity(hovering ? 0.14 : 0), radius: hovering ? 6 : 0, y: hovering ? 3 : 0)
            .onHover { inside in
                if reduceMotion { hovering = inside } else { withAnimation(Animation.spring(response: 0.28, dampingFraction: 0.7)) { hovering = inside } }
            }
    }
}

/// Each item in a list slides up a beat after the one before it.
struct KDStagger: ViewModifier {
    var index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 10)
            .onAppear {
                if reduceMotion { shown = true; return }
                let delay = min(Double(index), 12) * 0.035
                withAnimation(Animation.spring(response: 0.4, dampingFraction: 0.82).delay(delay)) { shown = true }
            }
    }
}

extension View {
    func kdPageIn() -> some View { modifier(KDPageIn()) }
    func kdHoverLift(_ amount: CGFloat = 1.012) -> some View { modifier(KDHoverLift(amount: amount)) }
    func kdStagger(_ index: Int) -> some View { modifier(KDStagger(index: index)) }
}

// MARK: - Search Expand: a magnifier that opens into a field

struct KDExpandingSearch: View {
    @Binding var text: String
    var prompt: String
    var openWidth: CGFloat = 250
    @State private var open = false
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOpen: Bool { open || !text.isEmpty }

    var body: some View {
        HStack(spacing: 6) {
            Button {
                withAnimation(reduceMotion ? nil : KDMotion.glide) { open = true }
                focused = true
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Butter.cocoa)
                    .rotationEffect(.degrees(isOpen && !reduceMotion ? -8 : 0))
                    .scaleEffect(isOpen && !reduceMotion ? 1.12 : 1)
            }
            .buttonStyle(.kdPress)
            .accessibilityLabel("Search")
            if isOpen {
                TextField(prompt, text: $text)
                    .textFieldStyle(.plain)
                    .font(KeyDoType.body)
                    .foregroundStyle(Butter.cocoa)
                    .focused($focused)
                    .transition(.opacity)
                Button {
                    text = ""
                    focused = false
                    withAnimation(reduceMotion ? nil : KDMotion.glide) { open = false }
                } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Butter.inkMuted) }
                    .buttonStyle(.kdPress)
                    .accessibilityLabel("Close search")
            }
        }
        .padding(.horizontal, 11).padding(.vertical, 7)
        .frame(width: isOpen ? openWidth : 38, alignment: .leading)
        .background(Capsule().fill(Butter.surface))
        .overlay(Capsule().stroke(isOpen ? Butter.coral.opacity(0.7) : Butter.cocoa.opacity(0.2), lineWidth: isOpen ? 1.5 : 1))
        .shadow(color: Butter.coral.opacity(isOpen ? 0.22 : 0), radius: 5)
        .animation(reduceMotion ? nil : KDMotion.glide, value: isOpen)
        .onChange(of: focused) { _, now in
            if !now && text.isEmpty { withAnimation(reduceMotion ? nil : KDMotion.glide) { open = false } }
        }
    }
}
