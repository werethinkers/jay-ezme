// One look for the builders (Prompt Builder, Collection Builder), in a calm command-palette style:
// flat panels with hairline borders, small radii, system font, quiet badges and key-cap chips.
// Colours are the KeyDo palette. Layout only; no behaviour lives here.
import SwiftUI

struct BuilderHeader<Trailing: View>: View {
    var symbol: String
    var title: String
    var subtitle: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Butter.coral, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(KeyDoType.section).foregroundStyle(Butter.cocoa)
                Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 12)
            trailing()
        }
    }
}

/// A numbered card. The number sits in a coral badge so the page reads top to bottom as steps.
struct BuilderCard<Content: View, Accessory: View>: View {
    var step: Int?
    var title: String
    var symbol: String
    var hint: String = ""
    var collapsible: Bool = false
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content
    @State private var open = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let step {
                    Text("\(step)").font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(Butter.coral)
                        .frame(width: 20, height: 20).background(Butter.coral.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(Butter.coral).frame(width: 20, height: 20)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Butter.cocoa)
                    if !hint.isEmpty { Text(hint).font(.system(size: 11.5)).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 8)
                if open || !collapsible { accessory() }
                if collapsible {
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .medium)).foregroundStyle(Butter.cocoa.opacity(0.45))
                        .rotationEffect(.degrees(open ? 0 : -90))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { if collapsible { withAnimation(.easeInOut(duration: 0.18)) { open.toggle() } } }
            if open || !collapsible { content() }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Butter.cream.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Butter.cocoa.opacity(0.09), lineWidth: 0.5))
    }
}

extension BuilderCard where Accessory == EmptyView {
    init(step: Int? = nil, title: String, symbol: String, hint: String = "", collapsible: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.init(step: step, title: title, symbol: symbol, hint: hint, collapsible: collapsible, accessory: { EmptyView() }, content: content)
    }
}

struct BuilderStepPill: View {
    var number: Int
    var title: String
    var done = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: done ? "checkmark" : "\(number).circle.fill")
                .font(.system(size: done ? 9 : 13, weight: .semibold))
                .foregroundStyle(done ? .white : Butter.coral)
                .frame(width: 18, height: 18)
                .background(done ? Butter.coral : Color.clear, in: Circle())
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Butter.cocoa)
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(Butter.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
    }
}

struct BuilderStatusPill: View {
    var text: String
    var symbol: String
    var tint: Color = Butter.coral

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// Small rounded insert button such as "# Collections".
struct BuilderChipLabel: View {
    var text: String
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).font(.system(size: 11, weight: .medium)) }
            Text(text).font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(Butter.cocoa)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Butter.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Butter.cocoa.opacity(0.12), lineWidth: 0.5))
    }
}

/// A site to send a prompt to: coloured initial, name, and a clear sending state.
struct BuilderSiteTile: View {
    var name: String
    var sending: Bool
    var enabled: Bool
    var action: () -> Void
    @State private var hovering = false

    private var tint: Color {
        let palette: [Color] = [Butter.coral, Butter.dustyBlue, Color(red: 0.42, green: 0.62, blue: 0.45), Color(red: 0.62, green: 0.45, blue: 0.70), Color(red: 0.86, green: 0.62, blue: 0.22), Color(red: 0.30, green: 0.55, blue: 0.62)]
        let sum = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[sum % palette.count]
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(String(name.prefix(1)).uppercased())
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(sending ? Color.green : tint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.system(size: 13, weight: .medium)).foregroundStyle(Butter.cocoa).lineLimit(1)
                    Text(sending ? "Sending…" : "Send prompt").font(.system(size: 11)).foregroundStyle(sending ? .green : .secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: sending ? "checkmark.circle.fill" : "arrow.up.right").font(.system(size: 11, weight: .medium)).foregroundStyle(sending ? .green : tint)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(hovering && enabled ? Butter.cocoa.opacity(0.06) : Color.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(hovering && enabled ? tint.opacity(0.5) : Butter.cocoa.opacity(0.1), lineWidth: 0.5))
            .opacity(enabled ? 1 : 0.5)
            .animation(.easeOut(duration: 0.14), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// A one-line site button for a sideways row: letter badge and name, so ten sites fit in one slim strip.
struct BuilderSiteChip: View {
    var name: String
    var sending: Bool
    var enabled: Bool
    var action: () -> Void
    @State private var hovering = false

    private var tint: Color {
        let palette: [Color] = [Butter.coral, Butter.dustyBlue, Color(red: 0.42, green: 0.62, blue: 0.45), Color(red: 0.62, green: 0.45, blue: 0.70), Color(red: 0.86, green: 0.62, blue: 0.22)]
        let sum = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[sum % palette.count]
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text(String(name.prefix(1)).uppercased())
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 20, height: 20).background(sending ? Color.green : tint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                Text(sending ? "Sending\u{2026}" : name).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Butter.cocoa).lineLimit(1).fixedSize()
                Image(systemName: sending ? "checkmark.circle.fill" : "arrow.up.right").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(sending ? .green : tint)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(hovering && enabled ? Butter.cocoa.opacity(0.06) : Color.white.opacity(0.75), in: Capsule())
            .overlay(Capsule().stroke(hovering && enabled ? tint.opacity(0.5) : Butter.cocoa.opacity(0.12), lineWidth: 0.5))
            .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(enabled ? "Send the prompt to \(name)" : "Write a prompt or attach media first")
    }
}

/// The Desktop File Renamer inside Collection Builder, so files can be tidied before a collection is built from them.
struct CollectionFileRenamerBox: View {
    @State private var open = false

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            FileRenamerView().padding(.top, 8)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Give a batch of files clear names first").font(.system(size: 13, weight: .semibold))
                Text("The same File Renamer as in the Files area and MyDatabase: pick files, choose a rule, preview, rename.")
                    .font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
        }
    }
}
