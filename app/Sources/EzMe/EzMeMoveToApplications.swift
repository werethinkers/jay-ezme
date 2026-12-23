import AppKit

/// When KeyDo is opened from Downloads, a zip or a disk image, macOS runs it from a temporary read-only place and
/// updates cannot be installed. This offers to move KeyDo into Applications once, then reopens it from there.
enum MoveToApplications {
    private static let askedKey = "keydoMoveToApplicationsAsked"

    private static func runsFromTemporaryPlace(_ app: URL) -> Bool {
        let path = app.standardizedFileURL.path
        if path.hasPrefix("/Applications/") { return false }
        if path.hasPrefix(NSHomeDirectory() + "/Applications/") { return false }
        return path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/") || path.contains("/Downloads/")
    }

    @MainActor static func offerIfNeeded() {
        if keydoIslandDemo { return }   // the test app must never take the place of the real KeyDo
        if UserDefaults.standard.string(forKey: "EzMeUpdateFeed") != nil { return }
        let current = Bundle.main.bundleURL
        guard runsFromTemporaryPlace(current) else { return }
        // Ask at most once a day, so choosing "Not now" does not nag.
        let last = UserDefaults.standard.double(forKey: askedKey)
        if last > 0, Date().timeIntervalSince1970 - last < 86_400 { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: askedKey)

        let alert = NSAlert()
        alert.messageText = "Move KeyDo to Applications?"
        alert.informativeText = "KeyDo is running from a temporary place, so it cannot update itself. Moving it to Applications takes a second, and KeyDo reopens from there. Your shortcuts and settings are kept."
        alert.addButton(withTitle: "Move to Applications")
        alert.addButton(withTitle: "Not now")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        move(from: current)
    }

    @MainActor private static func move(from current: URL) {
        let fm = FileManager.default
        var folder = URL(fileURLWithPath: "/Applications", isDirectory: true)
        if !fm.isWritableFile(atPath: folder.path) {
            folder = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let destination = folder.appendingPathComponent("EzMe.app")
        do {
            if fm.fileExists(atPath: destination.path) { try fm.trashItem(at: destination, resultingItemURL: nil) }
            let copy = Process()
            copy.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            copy.arguments = [current.path, destination.path]
            try copy.run()
            copy.waitUntilExit()
            guard copy.terminationStatus == 0 else { throw NSError(domain: "KeyDoMove", code: 1) }
            let clean = Process()
            clean.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
            clean.arguments = ["-dr", "com.apple.quarantine", destination.path]
            try? clean.run()
            clean.waitUntilExit()
            let open = Process()
            open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            open.arguments = ["-n", destination.path]
            try open.run()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { NSApp.terminate(nil) }
        } catch {
            let alert = NSAlert()
            alert.messageText = "KeyDo could not move itself"
            alert.informativeText = "Drag KeyDo into the Applications folder yourself, then open it from there."
            alert.runModal()
            NSWorkspace.shared.activateFileViewerSelecting([current])
        }
    }
}
