// EzMeWishNew.swift
// One way to make an app: Wish Studio's four steps (Prompt, Design, Activate, Use). Every "New app", "Create app" and
// "New template" button elsewhere in KeyDo now asks for it here instead of opening an older builder.
import SwiftUI

extension Notification.Name {
    static let keydoNewWishApp = Notification.Name("KeyDoNewWishApp")
}

enum WishNewRequest {
    static let pendingKey = "keydoPendingNewWish"

    /// Opens Wish Studio on a brand new app, from anywhere in KeyDo.
    static func ask() {
        UserDefaults.standard.set(true, forKey: pendingKey)
        NotificationCenter.default.post(name: .keydoNewWishApp, object: nil)
    }
}

extension WishStudioModel {
    /// Makes the new blank app that a button elsewhere asked for, and opens it on step 1.
    func startPendingNewWish() {
        guard UserDefaults.standard.bool(forKey: WishNewRequest.pendingKey) else { return }
        UserDefaults.standard.set(false, forKey: WishNewRequest.pendingKey)
        simple = true
        let name = DesignNames.unique("New wish", taken: store.apps.map { $0.name })
        var fresh = WishApp(name: name)
        fresh.kind = .greeting
        store.apps.append(fresh)
        UserDefaults.standard.set(name, forKey: "wishHeading." + fresh.id)
        status = "Made \(name)."
        openApp(fresh.id)
    }
}

/// Lets Wish Studio react to a request that arrives while it is already open, or just before it opens.
struct WishNewRequestModifier: ViewModifier {
    @ObservedObject var model: WishStudioModel

    func body(content: Content) -> some View {
        content
            .onAppear { DispatchQueue.main.async { model.startPendingNewWish() } }
            .onReceive(NotificationCenter.default.publisher(for: .keydoNewWishApp)) { _ in
                DispatchQueue.main.async { model.startPendingNewWish() }
            }
    }
}
