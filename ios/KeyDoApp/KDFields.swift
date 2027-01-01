import SwiftUI

/// A text field in KeyDo's look, with a placeholder that can be read.
struct KDTextField: View {
    let placeholder: String
    @Binding var text: String
    var lines: ClosedRange<Int>? = nil

    var body: some View {
        Group {
            if let lines = lines {
                TextField("", text: $text, prompt: Text(placeholder).foregroundColor(Butter.inkMuted), axis: .vertical)
                    .lineLimit(lines)
            } else {
                TextField("", text: $text, prompt: Text(placeholder).foregroundColor(Butter.inkMuted))
            }
        }
        .kdField()
    }
}

/// One shortcut as a card: its letters, name and the start of its text.
struct ShortcutCard: View {
    let shortcut: Shortcut
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            Text(shortcut.key)
                .font(ZervaFonts.text(14, .bold))
                .foregroundColor(Butter.onCoral)
                .padding(.horizontal, 10).frame(minWidth: 44, minHeight: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Butter.coral))
            VStack(alignment: .leading, spacing: 2) {
                Text(shortcut.name).font(ZervaFonts.text(16, .semibold)).foregroundColor(Butter.cocoa).lineLimit(1)
                Text(shortcut.text.replacingOccurrences(of: "\n", with: " "))
                    .font(ZervaFonts.text(14)).foregroundColor(Butter.inkMuted).lineLimit(2)
            }
            Spacer(minLength: 0)
            if let trailing = trailing {
                Image(systemName: trailing).font(.system(size: 15, weight: .semibold)).foregroundColor(Butter.inkMuted)
            }
        }
        .kdCard(padding: 12, radius: 16)
    }
}
