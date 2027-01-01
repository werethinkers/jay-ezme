// EzMeToolBoxMac.swift
// What the tools ask the Mac to do: windows, sound, screen, network, codes. Each needs no permission except where macOS asks for one:
// moving windows and pressing keys need Accessibility, screen pictures need Screen Recording, and Dark Mode and the Trash ask once.
import SwiftUI
import AppKit
import AVFoundation
import Carbon.HIToolbox
import CoreImage.CIFilterBuiltins
import Vision

@MainActor enum KDBoxMac {
    typealias Made = KDBoxDo.Made

    static func run(_ job: [String: Any], app: NSRunningApplication?) async -> Made {
        let words = { (key: String) -> String in job[key] as? String ?? "" }
        let number = { (key: String) -> Double in (job[key] as? NSNumber)?.doubleValue ?? 0 }
        let on = { (key: String) -> Bool in job[key] as? Bool ?? false }
        switch words("do") {
        // Windows
        case "window": return KDWindows.place(words("place"), app: app)
        case "hide-others":
            let front = app ?? NSWorkspace.shared.frontmostApplication
            for other in NSWorkspace.shared.runningApplications where other.activationPolicy == .regular && other != front && !other.isHidden { other.hide() }
            return Made(note: "Only " + (front?.localizedName ?? "this app"))
        case "hide-all":
            for other in NSWorkspace.shared.runningApplications where other.activationPolicy == .regular { other.hide() }
            return Made(note: "All hidden")
        case "layout-save": return KDWindows.save(words("name"))
        case "layout-load": return await KDWindows.load(words("name"))
        // Sleep and screen
        case "lock":
            guard AXIsProcessTrusted() else { _ = await KDShell.run("/usr/bin/pmset", ["displaysleepnow"]); return Made(note: "Screen off") }
            KDKeys.key(kVK_ANSI_Q, [.maskControl, .maskCommand]); return Made(quiet: true)
        case "sleep": return ok(await KDShell.run("/usr/bin/pmset", ["sleepnow"]), "Good night")
        case "screen-off": return ok(await KDShell.run("/usr/bin/pmset", ["displaysleepnow"]), "Screen off")
        case "screen-saver": return ok(await KDShell.run("/usr/bin/open", ["-a", "ScreenSaverEngine"]), "Screen saver")
        case "awake": return awake(Int(number("minutes")))
        case "dark":
            let to = words("to") == "dark" ? "true" : words("to") == "light" ? "false" : "not dark mode"
            return script("tell application \"System Events\" to tell appearance preferences to set dark mode to " + to, "Changed", need: "System Events")
        // Sound
        case "loudness", "volume": return ok(await osa("set volume output volume \(Int(number("to")))"), "Loudness \(Int(number("to")))")
        case "mute": return ok(await osa("set volume output muted " + (on("on") ? "true" : "false")), on("on") ? "Sound off" : "Sound on")
        case "mic": return await microphone(on("on"))
        case "mic-switch":
            let level = Int((await osa("input volume of (get volume settings)")).out.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
            return await microphone(level == 0)
        // Words, with what the Mac knows by itself. No key and no account.
        case "spelling": return KDWords.spelling(words("text"))
        case "translate": return await KDWords.translate(words("text"), to: words("to"))
        case "music-stop":
            // Only a player that is open and playing is asked, so nothing starts by mistake.
            for id in ["com.apple.Music", "com.spotify.client"] where !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
                let done = script("tell application id \"" + id + "\"\nif player state is playing then pause\nend tell", "Music off", need: id == "com.apple.Music" ? "Music" : "Spotify")
                if done.problem != nil { return done }
            }
            return Made(quiet: true)
        case "media", "light":
            // Without this permission macOS throws the key press away and says nothing.
            guard AXIsProcessTrusted() else { return Made(problem: KDHands.problem) }
            if words("do") == "light" { for _ in 0..<2 { media(on("up") ? 2 : 3) }; return Made(note: on("up") ? "Brighter" : "Darker") }
            media(["play": 16, "next": 17, "previous": 18][words("key")] ?? 16); return Made(quiet: true)
        // Network and facts
        case "wifi": return await wifi(on("on"))
        case "ip": return await address()
        case "battery": return await battery()
        case "storage": return storage()
        case "busy": return await busy()
        case "mac-info": return await about()
        case "currency": return await currency(number("amount"), words("from"), words("to"))
        // Clean up
        case "trash": return script("tell application \"Finder\" to empty the trash", "The Trash is empty", need: "Finder")
        case "eject": return eject()
        case "quit-all":
            let keep: Set<String> = ["com.apple.finder", Bundle.main.bundleIdentifier ?? ""]
            let open = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !keep.contains($0.bundleIdentifier ?? "") }
            for one in open { one.terminate() }
            return Made(note: open.count == 1 ? "1 app closed" : "\(open.count) apps closed")
        case "quit":
            let name = words("name").lowercased()
            guard let one = NSWorkspace.shared.runningApplications.first(where: { $0.activationPolicy == .regular && ($0.localizedName ?? "").lowercased() == name }) ?? NSWorkspace.shared.runningApplications.first(where: { $0.activationPolicy == .regular && ($0.localizedName ?? "").lowercased().contains(name) }) else { return Made(problem: words("name") + " is not open") }
            one.terminate(); return Made(note: (one.localizedName ?? "") + " closed")
        case "open-apps":
            var lost: [String] = []
            for name in job["names"] as? [String] ?? [] { if let url = KDMacApps.match(name) { _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) } else { lost.append(name) } }
            return lost.isEmpty ? Made(note: "Opened") : Made(problem: "Not on this Mac: " + lost.joined(separator: ", "))
        case "hidden-files": return await flip("com.apple.finder", "AppleShowAllFiles", normal: false, restart: "Finder", ("Hidden files are shown", "Hidden files are hidden"))
        case "desk-icons": return await flip("com.apple.finder", "CreateDesktop", normal: true, restart: "Finder", ("The icons are back", "The desk is clean. Nothing was moved"))
        case "dock": return await flip("com.apple.dock", "autohide", normal: false, restart: "Dock", ("The Dock hides now", "The Dock stays"))
        case "finder-again": return ok(await KDShell.run("/usr/bin/killall", ["Finder"]), "Finder starts again")
        case "clear-copy": NSPasteboard.general.clearContents(); return Made(note: "Forgotten")
        case "type-copy":
            guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else { return Made(problem: "Copy some text first") }
            guard let app, AXIsProcessTrusted() else { return Made(problem: KDHands.problem) }
            await KDKeys.type(text, into: app); return Made(note: "Typed")
        // Voice
        case "speak": Task { await KDVoiceOut.shared.say(words("text")) }; return Made(quiet: true)
        case "speak-stop": KDVoiceOut.shared.stop(); return Made(quiet: true)
        case "say-file": return await sayFile(words("text"))
        // KeyDo itself
        case "shortcut": return await shortcut(words("name"), words("text"))
        // Said and shown. A reminder that only flashes up is missed.
        case "tell":
            let said = words("text")
            PillCenter.shared.offer(said, "OK", stay: 20) { KDVoiceOut.shared.stop() }
            if UserDefaults.standard.object(forKey: "keydoRoutineAloud") as? Bool ?? true, !KDTalk.shared.on, KDQuietGate.open { Task { await KDVoiceOut.shared.say((KDPal.buddy ? KDPal.pick(["Hey. ", "Psst. ", ""]) : "") + said) } }
            return Made(quiet: true)
        case "phrase":
            let said = words("text")
            if KDAide.read(said, strict: false) == .brief { KDAideRunner.shared.brief(aloud: true); return Made(quiet: true) }
            if let job = KDAide.read(said, strict: false, hasApp: { KDMacApps.match($0) != nil }) { KDAideRunner.shared.run(job, into: app); return Made(quiet: true) }
            if let done = KDHandyRunner.run(said) { return Made(note: done) }
            if let heard = KDToolBox.hear(said, strict: false), heard.id != "phrase" { KDBoxDo.start(heard.id, values: heard.values, input: KDBoxInput.copied(), app: app); return Made(quiet: true) }
            return Made(problem: "I do not know how to do \u{201C}" + said + "\u{201D}")
        case "timer":
            let seconds = Int(number("seconds"))
            KDTimers.shared.add(seconds: seconds, label: words("label")); return Made(note: "In " + KDHandy.spokenLength(seconds))
        case "breathe": breathe(); return Made(quiet: true)
        case "day": KDAideRunner.shared.run(.tips, into: app); return Made(quiet: true)
        // Screen pictures and codes
        case "shot": return await shot(words("kind"))
        case "scan-code": return await scan()
        case "qr": return code(words("text"), bar: false)
        case "barcode": return code(words("text"), bar: true)
        // Places
        case "folder":
            let path = words("path"), url = path.hasPrefix("/") ? URL(fileURLWithPath: path) : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(path)
            return NSWorkspace.shared.open(url) ? Made(note: "Opened") : Made(problem: "That folder is not there")
        case "newest":
            guard let file = newest() else { return Made(problem: "Downloads is empty") }
            if on("open") { NSWorkspace.shared.open(file) } else { NSWorkspace.shared.activateFileViewerSelecting([file]) }
            return Made(note: file.lastPathComponent)
        case "settings":
            guard let url = URL(string: "x-apple.systempreferences:" + words("page")) else { return Made(problem: "That page is not there") }
            return NSWorkspace.shared.open(url) ? Made(note: "Opened") : Made(problem: "System Settings did not open")
        default: return Made(problem: "This tool needs a newer KeyDo")
        }
    }

    // MARK: Helpers

    private static func ok(_ result: (code: Int32, out: String), _ note: String) -> Made { result.code == 0 ? Made(note: note) : Made(problem: "The Mac said no: " + String(result.out.trimmingCharacters(in: .whitespacesAndNewlines).prefix(90))) }
    private static func osa(_ line: String) async -> (code: Int32, out: String) { await KDShell.run("/usr/bin/osascript", ["-e", line], limit: 10) }

    /// Asks another app of the Mac. macOS shows its own question the first time.
    private static func script(_ source: String, _ note: String, need: String) -> Made {
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        guard let error else { return Made(note: note) }
        if (error[NSAppleScript.errorNumber] as? Int) == -1743 {
            if let page = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") { NSWorkspace.shared.open(page) }
            return Made(problem: "Turn on \u{201C}" + need + "\u{201D} for KeyDo in this list, then try again")
        }
        return Made(problem: String((error[NSAppleScript.errorMessage] as? String ?? "The Mac said no").prefix(120)))
    }

    private static var rest: DispatchWorkItem?
    private static func awake(_ minutes: Int) -> Made {
        rest?.cancel()
        KDMacTools.keepAwake(true)
        let over = DispatchWorkItem { MainActor.assumeIsolated { if KDMacTools.isAwake { KDMacTools.keepAwake(false) } } }
        rest = over
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(minutes) * 60, execute: over)
        return Made(note: "Awake for " + KDHandy.spokenLength(minutes * 60))
    }

    /// The same signal as the music and light keys on the keyboard.
    private static func media(_ key: Int32) {
        for down in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00)
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: Int(key) << 16 | (down ? 0xA : 0xB) << 8, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    private static func microphone(_ on: Bool) async -> Made {
        let key = "keydoMicLevel"
        if on {
            let level = UserDefaults.standard.object(forKey: key) as? Int ?? 75
            return ok(await osa("set volume input volume \(max(20, level))"), "Microphone on")
        }
        let now = Int((await osa("input volume of (get volume settings)")).out.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 75
        if now > 0 { UserDefaults.standard.set(now, forKey: key) }
        return ok(await osa("set volume input volume 0"), "Microphone off, in every app")
    }

    private static func wifi(_ on: Bool) async -> Made {
        let ports = (await KDShell.run("/usr/sbin/networksetup", ["-listallhardwareports"])).out.components(separatedBy: "\n")
        guard let at = ports.firstIndex(where: { $0.contains("Wi-Fi") }), ports.indices.contains(at + 1), let device = ports[at + 1].components(separatedBy: ": ").last else { return Made(problem: "No Wi-Fi on this Mac") }
        _ = await KDShell.run("/usr/sbin/networksetup", ["-setairportpower", device, on ? "on" : "off"])
        let now = (await KDShell.run("/usr/sbin/networksetup", ["-getairportpower", device])).out
        if now.contains(on ? ": On" : ": Off") { return Made(note: on ? "Wi-Fi on" : "Wi-Fi off") }
        if let page = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension") { NSWorkspace.shared.open(page) }
        return Made(problem: "This Mac wants you to press the switch yourself")
    }

    private static func address() async -> Made {
        var list: UnsafeMutablePointer<ifaddrs>?, own: [String] = []
        if getifaddrs(&list) == 0 {
            var next = list
            while let one = next {
                let name = String(cString: one.pointee.ifa_name)
                if let place = one.pointee.ifa_addr, place.pointee.sa_family == UInt8(AF_INET), name.hasPrefix("en") {
                    var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(place, socklen_t(place.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 { own.append(String(cString: host)) }
                }
                next = one.pointee.ifa_next
            }
            freeifaddrs(list)
        }
        var seen = "not reachable"
        if let url = URL(string: "https://api.ipify.org"), let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 8)), let text = String(data: data, encoding: .utf8), text.count < 46 { seen = text }
        return Made(text: "In this network: " + (own.first ?? "not connected") + "\nOn the web: " + seen)
    }

    private static func battery() async -> Made {
        let now = (await KDShell.run("/usr/bin/pmset", ["-g", "batt"])).out
        guard let level = now.range(of: "\\d+%", options: .regularExpression) else { return Made(text: "This Mac has no battery") }
        var lines = [String(now[level]) + (now.contains("AC Power") ? ", plugged in" : ", on battery")]
        if let left = now.range(of: "\\d+:\\d\\d", options: .regularExpression), String(now[left]) != "0:00" { lines.append((now.contains("discharging") ? "Lasts about " : "Full in about ") + String(now[left]) + " h") }
        let more = (await KDShell.run("/usr/sbin/system_profiler", ["SPPowerDataType"], limit: 20)).out
        for line in more.components(separatedBy: "\n") {
            let part = line.trimmingCharacters(in: .whitespaces)
            if part.hasPrefix("Cycle Count:") { lines.append("Charged " + part.dropFirst(13) + " times") }
            if part.hasPrefix("Maximum Capacity:") { lines.append("Holds " + part.dropFirst(18) + " of what it did when new") }
            if part.hasPrefix("Condition:") { lines.append("Condition: " + part.dropFirst(11)) }
        }
        return Made(text: lines.joined(separator: "\n"))
    }

    private static func storage() -> Made {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        let disks = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        let lines = disks.compactMap { url -> String? in
            guard let info = try? url.resourceValues(forKeys: Set(keys)), let all = info.volumeTotalCapacity, all > 0 else { return nil }
            let free = max(info.volumeAvailableCapacityForImportantUsage ?? 0, Int64(info.volumeAvailableCapacity ?? 0))
            return (info.volumeName ?? url.lastPathComponent) + ": " + KDBoxFiles.size(free) + " free of " + KDBoxFiles.size(Int64(all)) + " (\(Int(Double(free) / Double(all) * 100))%)"
        }
        return lines.isEmpty ? Made(problem: "No disk answered") : Made(text: lines.joined(separator: "\n"))
    }

    /// The five programs that use most of the processor at this moment.
    private static func busy() async -> Made {
        let out = (await KDShell.run("/bin/ps", ["-Aceo", "pcpu,pmem,comm", "-r"])).out.components(separatedBy: "\n").dropFirst()
        let lines = out.prefix(12).compactMap { line -> String? in
            let part = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard part.count == 3, let load = Double(part[0].replacingOccurrences(of: ",", with: ".")), load >= 1 else { return nil }
            return "\(Int(load.rounded()))%  " + part[2]
        }
        return Made(text: lines.isEmpty ? "Nothing works hard right now" : lines.prefix(6).joined(separator: "\n") + "\n\n100% is one whole core of the chip. Quit what you do not need.")
    }

    private static func about() async -> Made {
        func sys(_ name: String) -> String { var size = 0; sysctlbyname(name, nil, &size, nil, 0); guard size > 0 else { return "" }; var text = [CChar](repeating: 0, count: size); sysctlbyname(name, &text, &size, nil, 0); return String(cString: text) }
        let info = ProcessInfo.processInfo, up = Int(info.systemUptime)
        var lines = [sys("machdep.cpu.brand_string") + ", " + sys("hw.model"), "\(info.physicalMemory / 1_073_741_824) GB memory, \(info.processorCount) cores", "macOS " + info.operatingSystemVersionString.replacingOccurrences(of: "Version ", with: "")]
        if let screen = NSScreen.main { lines.append("Screen \(Int(screen.frame.width * screen.backingScaleFactor)) \u{00D7} \(Int(screen.frame.height * screen.backingScaleFactor))") }
        lines.append("On for " + (up >= 86400 ? "\(up / 86400) days" : KDHandy.spokenLength(up)) + (up > 14 * 86400 ? ". A restart would do it good" : ""))
        return Made(text: lines.joined(separator: "\n"))
    }

    private static func currency(_ amount: Double, _ from: String, _ to: String) async -> Made {
        guard from != to else { return Made(text: KDHandy.show(amount) + " " + to) }
        guard let url = URL(string: "https://api.frankfurter.dev/v1/latest?base=\(from)&symbols=\(to)"), let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 10)), let answer = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let rate = ((answer["rates"] as? [String: Any])?[to] as? NSNumber)?.doubleValue else { return Made(problem: "The rate did not arrive. Are you online?") }
        let format = NumberFormatter(); format.numberStyle = .decimal; format.minimumFractionDigits = 2; format.maximumFractionDigits = 2
        func show(_ value: Double) -> String { format.string(from: NSNumber(value: value)) ?? "\(value)" }
        return Made(text: show(amount) + " " + from + " is " + show(amount * rate) + " " + to + "\n1 " + from + " is " + String(format: "%.4f", rate) + " " + to + "\nEuropean Central Bank, " + (answer["date"] as? String ?? "") + ". A bank or card gives a little less.")
    }

    private static func eject() -> Made {
        let keys: [URLResourceKey] = [.volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsInternalKey, .volumeIsLocalKey]
        var out = 0, stuck: [String] = []
        for url in FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? [] where url.path != "/" {
            guard let info = try? url.resourceValues(forKeys: Set(keys)), info.volumeIsLocal == true, info.volumeIsInternal != true else { continue }
            do { try NSWorkspace.shared.unmountAndEjectDevice(at: url); out += 1 } catch { stuck.append(url.lastPathComponent) }
        }
        if !stuck.isEmpty { return Made(problem: "Still in use: " + stuck.joined(separator: ", ")) }
        return Made(note: out == 0 ? "No disk to eject" : "You can pull \(out == 1 ? "it" : "them") out now")
    }

    /// Turns one of the Mac's own switches around.
    private static func flip(_ domain: String, _ key: String, normal: Bool, restart: String, _ says: (String, String)) async -> Made {
        let raw = (await KDShell.run("/usr/bin/defaults", ["read", domain, key])).out.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let now = ["1", "true", "yes"].contains(raw) ? true : ["0", "false", "no"].contains(raw) ? false : normal
        let written = await KDShell.run("/usr/bin/defaults", ["write", domain, key, "-bool", now ? "false" : "true"])
        guard written.code == 0 else { return ok(written, "") }
        _ = await KDShell.run("/usr/bin/killall", [restart])
        return Made(note: now ? says.1 : says.0)
    }

    private static func shortcut(_ name: String, _ text: String) async -> Made {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("keydo-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let out = folder.appendingPathComponent("out.txt")
        var arguments = ["run", name, "--output-path", out.path]
        if !text.isEmpty { let file = folder.appendingPathComponent("in.txt"); try? text.write(to: file, atomically: true, encoding: .utf8); arguments += ["--input-path", file.path] }
        let done = await KDShell.run("/usr/bin/shortcuts", arguments, limit: 180)
        guard done.code == 0 else { return Made(problem: "The Shortcuts app said: " + String(done.out.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))) }
        if let words = try? String(contentsOf: out, encoding: .utf8), !words.isEmpty { return Made(text: words) }
        return Made(note: name + " is done")
    }

    private static func sayFile(_ text: String) async -> Made {
        let rough = FileManager.default.temporaryDirectory.appendingPathComponent("keydo-" + UUID().uuidString + ".aiff"), paper = rough.deletingPathExtension().appendingPathExtension("txt")
        defer { try? FileManager.default.removeItem(at: rough); try? FileManager.default.removeItem(at: paper) }
        try? text.write(to: paper, atomically: true, encoding: .utf8)
        let spoken = await KDShell.run("/usr/bin/say", ["-o", rough.path, "-f", paper.path], limit: 300)
        guard spoken.code == 0 else { return ok(spoken, "") }
        let out = KDBoxFiles.free(KDBoxFiles.downloads.appendingPathComponent("Spoken " + KDBoxFiles.stamp() + ".m4a"))
        let made = await KDShell.run("/usr/bin/afconvert", [rough.path, out.path, "-f", "m4af", "-d", "aac"], limit: 120)
        return made.code == 0 ? Made(files: [out]) : ok(made, "")
    }

    private static func breathe() {
        Task { @MainActor in
            for round in 1...5 {
                PillCenter.shared.say(round == 1 ? "Breathe in slowly" : "In")
                try? await Task.sleep(nanoseconds: 4_500_000_000)
                PillCenter.shared.say(round == 5 ? "And out. Well done" : "And out")
                try? await Task.sleep(nanoseconds: 6_000_000_000)
            }
        }
    }

    // MARK: Pictures of the screen

    private static func allowed() -> Bool {
        if CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() { return true }
        if let page = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(page) }
        return false
    }

    private static func shot(_ kind: String) async -> Made {
        if kind == "film" { return ok(await KDShell.run("/usr/bin/open", ["-b", "com.apple.screenshot.launcher"]), "Press Record") }
        guard allowed() else { return Made(problem: "Allow Screen Recording for KeyDo, then try again") }
        let before = NSPasteboard.general.changeCount
        let file = KDBoxFiles.free(KDBoxFiles.desktop.appendingPathComponent("Screen " + KDBoxFiles.stamp() + ".png"))
        let arguments: [String] = kind == "area-file" ? ["-i", file.path] : kind == "window" ? ["-i", "-w", "-o", "-c"] : kind == "screen" ? ["-c"] : kind == "later" ? ["-T", "5", "-c"] : ["-i", "-c"]
        if kind == "later" { PillCenter.shared.say("In five seconds") }
        _ = await KDShell.run("/usr/sbin/screencapture", arguments, limit: 180)
        if kind == "area-file" { return FileManager.default.fileExists(atPath: file.path) ? Made(files: [file]) : Made(quiet: true) }
        return NSPasteboard.general.changeCount == before ? Made(quiet: true) : Made(note: "Picture copied")
    }

    private static func scan() async -> Made {
        guard allowed() else { return Made(problem: "Allow Screen Recording for KeyDo, then try again") }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("keydo-" + UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        _ = await KDShell.run("/usr/sbin/screencapture", ["-i", "-x", file.path], limit: 180)
        guard let picture = KDBoxFiles.picture(file) else { return Made(quiet: true) }
        return read(picture)
    }

    /// The link or words in a QR code or barcode.
    static func read(_ picture: CGImage) -> Made {
        let request = VNDetectBarcodesRequest()
        try? VNImageRequestHandler(cgImage: picture, options: [:]).perform([request])
        let found = (request.results ?? []).compactMap { $0.payloadStringValue }
        return found.isEmpty ? Made(problem: "There is no code in that part") : Made(text: found.joined(separator: "\n"))
    }

    static func drawn(_ text: String, bar: Bool) -> Data? {
        let image: CIImage?
        if bar { let filter = CIFilter.code128BarcodeGenerator(); filter.message = Data(text.utf8); filter.quietSpace = 10; filter.barcodeHeight = 60; image = filter.outputImage } else { let filter = CIFilter.qrCodeGenerator(); filter.message = Data(text.utf8); filter.correctionLevel = text.count > 300 ? "L" : "M"; image = filter.outputImage }
        guard let image else { return nil }
        let scale = bar ? 6 : max(8, 1000 / image.extent.width), big = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: -image.extent.minX, y: -image.extent.minY))
        // A white edge all around, or some phones do not find it.
        let edge = bar ? 0 : scale * 3
        let ground = CIImage(color: .white).cropped(to: big.extent.insetBy(dx: -edge, dy: -edge))
        guard let made = CIContext().createCGImage(big.composited(over: ground), from: ground.extent) else { return nil }
        return NSBitmapImageRep(cgImage: made).representation(using: .png, properties: [:])
    }

    private static func code(_ text: String, bar: Bool) -> Made {
        guard text.utf8.count <= (bar ? 80 : 2300) else { return Made(problem: "That is too long for a code") }
        guard let png = drawn(text, bar: bar), let image = NSImage(data: png) else { return Made(problem: "The code could not be drawn") }
        func copy() { NSPasteboard.general.clearContents(); NSPasteboard.general.setData(png, forType: .png) }
        KDAideRunner.shared.last = png
        KDSheet.shared.show(bar ? "Barcode" : "QR code", text: text.hasPrefix("WIFI:") || text.hasPrefix("BEGIN:") ? "" : String(text.prefix(120)), image: image, buttons: [
            KDSheetButton(title: "Copy", main: true, run: { copy(); PillCenter.shared.done("Copied") }),
            KDSheetButton(title: "Save", run: { let file = KDBoxFiles.free(KDBoxFiles.downloads.appendingPathComponent((bar ? "Barcode " : "QR code ") + KDBoxFiles.stamp() + ".png")); if (try? png.write(to: file)) != nil { KDBoxDo.filed(KDBoxDo.Made(files: [file])) } }),
        ])
        return Made(quiet: true)
    }

    private static func newest() -> URL? {
        let list = (try? FileManager.default.contentsOfDirectory(at: KDBoxFiles.downloads, includingPropertiesForKeys: [.addedToDirectoryDateKey, .contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        func day(_ url: URL) -> Date { let info = try? url.resourceValues(forKeys: [.addedToDirectoryDateKey, .contentModificationDateKey]); return info?.addedToDirectoryDate ?? info?.contentModificationDate ?? .distantPast }
        return list.max { day($0) < day($1) }
    }
}

// MARK: - Windows

/// Moves the windows of other apps, through Accessibility.
@MainActor enum KDWindows {
    typealias Made = KDBoxDo.Made
    private static var before: [CFHashCode: CGRect] = [:]
    private static let layouts = "keydoWindowLayouts"

    static func place(_ place: String, app: NSRunningApplication?) -> Made {
        guard AXIsProcessTrusted() else { return Made(problem: KDHands.problem) }
        if let count = ["two": 2, "three": 3, "four": 4][place] { return share(count) }
        let front = app.flatMap { $0.bundleIdentifier == Bundle.main.bundleIdentifier ? nil : $0 } ?? order().first.flatMap { NSRunningApplication(processIdentifier: $0.pid) }
        guard let front, let window = main(of: front) else { return Made(problem: "There is no window to move") }
        if place == "minimise" { AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue); return Made(quiet: true) }
        if place == "full-screen" {
            var value: CFTypeRef?
            AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &value)
            AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, (value as? Bool ?? false) ? kCFBooleanFalse : kCFBooleanTrue)
            return Made(quiet: true)
        }
        guard let now = frame(window) else { return Made(problem: "That window does not move") }
        let key = CFHash(window)
        if place == "back" { guard let old = before[key] else { return Made(problem: "This window was not moved yet") }; before[key] = now; set(window, old); return Made(quiet: true) }
        let screens = NSScreen.screens.map { area($0) }
        guard let at = screens.enumerated().max(by: { overlap($0.element, now) < overlap($1.element, now) })?.offset else { return Made(problem: "No screen was found") }
        let room = screens[at]
        before[key] = now
        if place == "next-screen" {
            guard screens.count > 1 else { return Made(problem: "There is only one screen") }
            let next = screens[(at + 1) % screens.count]
            set(window, CGRect(x: next.minX + (now.minX - room.minX) / room.width * next.width, y: next.minY + (now.minY - room.minY) / room.height * next.height, width: min(next.width, now.width / room.width * next.width), height: min(next.height, now.height / room.height * next.height)))
            return Made(quiet: true)
        }
        set(window, target(place, now, room))
        return Made(quiet: true)
    }

    /// Where a window goes, in the part of the screen without the menu bar and the Dock.
    static func target(_ place: String, _ now: CGRect, _ room: CGRect) -> CGRect {
        func part(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect { CGRect(x: (room.minX + room.width * x).rounded(), y: (room.minY + room.height * y).rounded(), width: (room.width * w).rounded(), height: (room.height * h).rounded()) }
        func middle(_ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: (room.midX - w / 2).rounded(), y: (room.midY - h / 2).rounded(), width: w.rounded(), height: h.rounded()) }
        let third = 1.0 / 3
        switch place {
        case "left": return part(0, 0, 0.5, 1)
        case "right": return part(0.5, 0, 0.5, 1)
        case "top": return part(0, 0, 1, 0.5)
        case "bottom": return part(0, 0.5, 1, 0.5)
        case "top-left": return part(0, 0, 0.5, 0.5)
        case "top-right": return part(0.5, 0, 0.5, 0.5)
        case "bottom-left": return part(0, 0.5, 0.5, 0.5)
        case "bottom-right": return part(0.5, 0.5, 0.5, 0.5)
        case "left-third": return part(0, 0, third, 1)
        case "middle-third": return part(third, 0, third, 1)
        case "right-third": return part(2 * third, 0, third, 1)
        case "left-two-thirds": return part(0, 0, 2 * third, 1)
        case "right-two-thirds": return part(third, 0, 2 * third, 1)
        case "full": return room
        case "almost": return part(0.04, 0.04, 0.92, 0.92)
        case "reading": return middle(min(room.width, max(760, room.width * 0.46)), room.height * 0.96)
        case "bigger", "smaller":
            let by: CGFloat = place == "bigger" ? 1.12 : 1 / 1.12
            let w = min(room.width, now.width * by), h = min(room.height, now.height * by)
            return CGRect(x: max(room.minX, min(room.maxX - w, now.midX - w / 2)).rounded(), y: max(room.minY, min(room.maxY - h, now.midY - h / 2)).rounded(), width: w.rounded(), height: h.rounded())
        default: return middle(min(now.width, room.width), min(now.height, room.height))
        }
    }

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat { let c = a.intersection(b); return c.isNull ? 0 : c.width * c.height }

    /// The free part of a screen, counted from the top left like Accessibility does.
    private static func area(_ screen: NSScreen) -> CGRect {
        let top = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY, free = screen.visibleFrame
        return CGRect(x: free.minX, y: top - free.maxY, width: free.width, height: free.height)
    }

    private static func main(of app: NSRunningApplication) -> AXUIElement? {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.6)
        for name in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() { return (value as! AXUIElement) }
        }
        return windows(of: app.processIdentifier).first
    }

    private static func windows(of pid: pid_t) -> [AXUIElement] {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, 0.6)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &value) == .success, let list = value as? [AXUIElement] else { return [] }
        return list.filter { window in
            var kind: CFTypeRef?
            AXUIElementCopyAttributeValue(window, kAXSubroleAttribute as CFString, &kind)
            return (kind as? String) == kAXStandardWindowSubrole as String
        }
    }

    private static func frame(_ window: AXUIElement) -> CGRect? {
        var place: CFTypeRef?, extent: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &place) == .success, AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &extent) == .success, let place, let extent, CFGetTypeID(place) == AXValueGetTypeID(), CFGetTypeID(extent) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(place as! AXValue, .cgPoint, &point), AXValueGetValue(extent as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }

    /// Size, place, and size again: some apps only take a size that fits where they are.
    private static func set(_ window: AXUIElement, _ box: CGRect) {
        var point = box.origin, size = box.size
        guard let place = AXValueCreate(.cgPoint, &point), let extent = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, place)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
    }

    /// The windows on the screen, the front one first.
    private static func order() -> [(pid: pid_t, box: CGRect)] {
        let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0, let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(), let raw = info[kCGWindowBounds as String] as? NSDictionary, let box = CGRect(dictionaryRepresentation: raw), box.width > 200, box.height > 160 else { return nil }
            return (pid, box)
        }
    }

    private static func share(_ count: Int) -> Made {
        var found: [AXUIElement] = []
        for one in order() where found.count < count {
            if let window = windows(of: one.pid).first(where: { window in
                guard let box = frame(window), !found.contains(where: { CFEqual($0, window) }) else { return false }
                return abs(box.minX - one.box.minX) < 6 && abs(box.minY - one.box.minY) < 6 && abs(box.width - one.box.width) < 6
            }) { found.append(window) }
        }
        guard found.count == count else { return Made(problem: found.count < 2 ? "There are not enough windows on the screen" : "Only \(found.count) windows are on the screen") }
        guard let first = frame(found[0]), let room = NSScreen.screens.map({ area($0) }).max(by: { overlap($0, first) < overlap($1, first) }) else { return Made(problem: "No screen was found") }
        let places = count == 2 ? ["left", "right"] : count == 3 ? ["left-third", "middle-third", "right-third"] : ["top-left", "top-right", "bottom-left", "bottom-right"]
        for (window, place) in zip(found, places) { if let now = frame(window) { before[CFHash(window)] = now; set(window, target(place, now, room)) } }
        return Made(quiet: true)
    }

    // MARK: Remembered places

    private struct Kept: Codable { var app: String; var name: String; var boxes: [[Double]] }

    static func save(_ name: String) -> Made {
        guard AXIsProcessTrusted() else { return Made(problem: KDHands.problem) }
        let kept = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isHidden && $0 != .current }.compactMap { app -> Kept? in
            guard let id = app.bundleIdentifier else { return nil }
            let boxes = windows(of: app.processIdentifier).compactMap { frame($0) }.map { [Double($0.minX), Double($0.minY), Double($0.width), Double($0.height)] }
            return boxes.isEmpty ? nil : Kept(app: id, name: app.localizedName ?? id, boxes: boxes)
        }
        guard !kept.isEmpty, let data = try? JSONEncoder().encode(kept) else { return Made(problem: "There are no windows to remember") }
        var all = UserDefaults.standard.dictionary(forKey: layouts) as? [String: Data] ?? [:]
        all[name.lowercased()] = data
        UserDefaults.standard.set(all, forKey: layouts)
        return Made(note: "\u{201C}" + name + "\u{201D} remembered, \(kept.count) app\(kept.count == 1 ? "" : "s")")
    }

    static func load(_ name: String) async -> Made {
        guard AXIsProcessTrusted() else { return Made(problem: KDHands.problem) }
        let all = UserDefaults.standard.dictionary(forKey: layouts) as? [String: Data] ?? [:]
        guard let data = all[name.lowercased()], let kept = try? JSONDecoder().decode([Kept].self, from: data) else { return Made(problem: "Nothing is remembered as \u{201C}" + name + "\u{201D}. Say: remember these windows as " + name) }
        for one in kept where !NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == one.app }) {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: one.app) { let how = NSWorkspace.OpenConfiguration(); how.activates = false; _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: how) }
        }
        var left = kept
        // New apps need a moment until their window is there.
        for _ in 0..<16 where !left.isEmpty {
            left.removeAll { one in
                guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == one.app }) else { return true }
                app.unhide()
                let open = windows(of: app.processIdentifier)
                guard !open.isEmpty else { return false }
                for (window, box) in zip(open, one.boxes) where box.count == 4 { set(window, CGRect(x: box[0], y: box[1], width: box[2], height: box[3])) }
                return true
            }
            if !left.isEmpty { try? await Task.sleep(nanoseconds: 500_000_000) }
        }
        return Made(note: left.isEmpty ? "\u{201C}" + name + "\u{201D} is back" : "Back, without " + left.map(\.name).joined(separator: ", "))
    }
}
