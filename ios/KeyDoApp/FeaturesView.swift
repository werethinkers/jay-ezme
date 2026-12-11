import SwiftUI

/// Every feature the keyboard knows. Switch one off and the keyboard stops showing it.
/// A feature that cannot work yet (for example the app it sends to is not installed) is hidden in
/// the keyboard automatically, and the reason is shown here.
struct FeaturesView: View {
    @EnvironmentObject var model: AppModel

    private var environment: FeatureEnvironment {
        // Full Access, text and clipboard can only be known inside the keyboard, so they count as met here.
        FeatureEnvironment(hasFullAccess: true, hasText: true, clipboardHasText: true,
                           installedSchemes: model.installedSchemes)
    }

    var body: some View {
        NavigationView {
            List {
                ForEach(FeatureCategory.allCases, id: \.self) { category in
                    let group = FeatureRegistry.all.filter { $0.category == category }
                    if !group.isEmpty {
                        Section(category.rawValue) {
                            ForEach(group, id: \.id) { feature in
                                row(feature)
                            }
                        }
                    }
                }
                Section {
                    Text("More features are on the way. Any feature that is not available on your phone is simply left out of the keyboard.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Features")
        }
        .navigationViewStyle(.stack)
    }

    private func row(_ feature: any KeyDoFeature) -> some View {
        let missing = environment.missing(for: feature.requirements)
        let binding = Binding<Bool>(
            get: { !model.disabledFeatures.contains(feature.id) },
            set: { on in
                if on { model.disabledFeatures.remove(feature.id) } else { model.disabledFeatures.insert(feature.id) }
            })
        return Toggle(isOn: binding) {
            HStack(spacing: 12) {
                Image(systemName: feature.symbol)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(feature.title)
                    if let reason = missing.first {
                        Text(reason.explanation).font(.footnote)
                    } else if feature.requirements.contains(.fullAccess) {
                        Text("Uses Allow Full Access").font(.footnote)
                    }
                }
            }
        }
    }
}
