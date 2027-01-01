import SwiftUI

/// Settings: turn the keyboard on, try it, and where to go in the iPhone's Settings.
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var trial = ""

    var body: some View {
        KDScreen {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Settings").font(ZervaFonts.text(34, .bold))
                    KDHeading(text: "Turn on the keyboard")
                    VStack(alignment: .leading, spacing: 12) {
                        step(1, "Open Settings, then General, Keyboard, Keyboards, Add New Keyboard, and choose KeyDo.")
                        step(2, "Tap KeyDo in that list and turn on Allow Full Access. The tools and voice need it.")
                        step(3, "In any app, hold the globe key and choose KeyDo.")
                        Button("Open iPhone Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .buttonStyle(KDProminentStyle())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kdCard()
                    KDHeading(text: "Try it here")
                    KDTextField(placeholder: "Tap here and switch to KeyDo", text: $trial, lines: 2...4)
                    KDHeading(text: "About")
                    HStack(spacing: 12) {
                        KDMark(size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("KeyDo").font(ZervaFonts.text(17, .bold))
                            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                                .font(ZervaFonts.text(14)).foregroundColor(Butter.inkMuted)
                        }
                        Spacer()
                    }
                    .kdCard(padding: 12, radius: 16)
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)").font(ZervaFonts.text(14, .bold)).foregroundColor(Butter.onCoral)
                .frame(width: 26, height: 26).background(Circle().fill(Butter.coral))
            Text(text).font(ZervaFonts.text(15)).foregroundColor(Butter.cocoa)
        }
    }
}
