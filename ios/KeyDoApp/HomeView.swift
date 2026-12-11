import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var practice = ""

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Image("KeyDoLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 44)
                        .padding(10)
                        .background(Brand.cream)
                        .cornerRadius(12)
                        .accessibilityLabel("KeyDo")
                    Text("Type less. Say less. Do more.")
                        .font(.headline)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Turn on the KeyDo keyboard").font(.title3).bold()
                        step(1, "Open Settings, then General, Keyboard, Keyboards.")
                        step(2, "Tap Add New Keyboard and choose KeyDo.")
                        step(3, "Tap KeyDo in the list and turn on Allow Full Access. Sending to other apps, paste and dictation need it.")
                        step(4, "In any app, hold the globe key and pick KeyDo.")
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .foregroundColor(Brand.charcoal)
                        .tint(Brand.coral)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Try it").font(.title3).bold()
                        TextField("Tap here, then switch to the KeyDo keyboard", text: $practice, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .lineLimit(3...6)
                        Text("Type a shortcut such as hbd and tap the suggestion above the keys.")
                            .font(.footnote)
                    }
                }
                .padding(20)
            }
            .navigationTitle("KeyDo")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.subheadline).bold()
                .foregroundColor(Brand.charcoal)
                .frame(width: 24, height: 24)
                .background(Brand.coral)
                .clipShape(Circle())
            Text(text).font(.body)
        }
    }
}
