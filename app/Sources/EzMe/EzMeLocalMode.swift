// EzMeLocalMode.swift
// KeyDo without an account. Everything a person makes stays in KeyDo's own folder on this Mac, and nothing is sent anywhere.
// An account is only for having the same things on a second Mac.
import SwiftUI
import AppKit

enum KeyDoServer {
    /// False while the address of the account database (EzMeUpdater.supabaseURL) is still the placeholder.
    /// Such a copy has nothing to sign in to, so it opens straight into KeyDo with every tool on.
    static let isSet = !EzMeUpdater.supabaseURL.contains("YOUR-DEV-PROJECT")
}

enum KeyDoLocal {
    static let name = "This Mac"
    private static let key = "keydoWithoutAccount"
    static var isOn: Bool { !KeyDoServer.isSet || UserDefaults.standard.bool(forKey: key) }

    static func turnOn() {
        UserDefaults.standard.set(true, forKey: key)
        bringPreviewAlong()
    }

    static func turnOff() { UserDefaults.standard.set(false, forKey: key) }

    /// Shortcuts made while trying KeyDo in preview mode come along the first time, so nothing seems lost.
    static func bringPreviewAlong() {
        let old = EzMeCloud.profileDirectoryPath(identity: "preview@ezme.test")
        let new = EzMeCloud.profileDirectoryPath(identity: name)
        let files = FileManager.default
        guard files.fileExists(atPath: old.path), !files.fileExists(atPath: new.path) else { return }
        try? files.copyItem(at: old, to: new)
    }
}

/// The account box in Settings while KeyDo runs without an account.
@MainActor struct KeyDoLocalAccountBox: View {
    var signIn: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "laptopcomputer").font(.system(size: 18, weight: .medium)).foregroundStyle(Butter.cocoa)
                .frame(width: 44, height: 44).background(Butter.tile, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Working on this Mac").font(ZervaFonts.text(16, .semibold)).foregroundStyle(Butter.cocoa)
                Text(KeyDoServer.isSet ? "Your shortcuts are saved here. Sign in to have them on your other Macs too."
                                       : "Your shortcuts are saved here. This test copy has no account database yet, so there is nothing to sign in to.")
                    .font(ZervaFonts.text(13.5)).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if KeyDoServer.isSet { Button("Sign in", action: signIn).buttonStyle(.kdBordered) }
        }
        .padding(16)
        .background(Butter.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
