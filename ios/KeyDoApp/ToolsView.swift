import SwiftUI

/// Tools: what the keyboard can do. Switch any off. Tools that cannot work here (app not installed and so on) are ignored by the keyboard.
struct ToolsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        KDScreen {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Tools").font(ZervaFonts.text(34, .bold))
                    Text("These show in the keyboard's grid. Tools that need an app you do not have, or Full Access, stay hidden there.")
                        .font(ZervaFonts.text(15)).foregroundColor(Butter.inkMuted)
                    ForEach(FeatureCategory.allCases, id: \.self) { category in
                        let group = FeatureRegistry.all.filter { $0.category == category }
                        if !group.isEmpty {
                            KDHeading(text: category.rawValue)
                            ForEach(group, id: \.id) { feature in row(feature) }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
            }
        }
    }

    private func row(_ feature: any KeyDoFeature) -> some View {
        let unmet = feature.requirements.filter { requirement in
            if case .appInstalled(let scheme) = requirement { return !model.installedSchemes.contains(scheme) }
            return false
        }
        return HStack(spacing: 12) {
            Image(systemName: feature.symbol).font(.system(size: 18, weight: .semibold)).foregroundColor(Butter.coral)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Butter.tile))
            VStack(alignment: .leading, spacing: 2) {
                Text(feature.title).font(ZervaFonts.text(16, .semibold)).foregroundColor(Butter.cocoa)
                if let first = unmet.first {
                    Text(first.explanation).font(ZervaFonts.text(13)).foregroundColor(Butter.inkMuted)
                } else if feature.requirements.contains(.fullAccess) {
                    Text(Requirement.fullAccess.explanation).font(ZervaFonts.text(13)).foregroundColor(Butter.inkMuted)
                }
            }
            Spacer(minLength: 0)
            Toggle("", isOn: Binding(
                get: { !model.disabledFeatures.contains(feature.id) },
                set: { on in
                    if on { model.disabledFeatures.remove(feature.id) } else { model.disabledFeatures.insert(feature.id) }
                }
            ))
            .labelsHidden().tint(Butter.coral)
            .accessibilityLabel(feature.title)
        }
        .kdCard(padding: 12, radius: 16)
    }
}
