// Ask Claude or ChatGPT from the Prompt Builder with the person's own subscription, through the official command-line apps
// (Claude Code and Codex). No API key is needed: they use the account the person signed in with.
import SwiftUI
import AppKit

enum PromptSubscription: String, CaseIterable, Identifiable {
    case claude, chatgpt
    var id: String { rawValue }
    var title: String { self == .claude ? "Claude" : "ChatGPT" }
    var command: String { self == .claude ? "claude" : "codex" }
    var installCommand: String { self == .claude ? "npm install -g @anthropic-ai/claude-code" : "npm install -g @openai/codex" }
    var signIn: String { self == .claude ? "Then type  claude  in Terminal once and sign in with your Claude account." : "Then type  codex  in Terminal once and choose Sign in with ChatGPT." }
    var loginArguments: [String] { self == .claude ? ["auth", "login"] : ["login"] }
    var statusArguments: [String] { self == .claude ? ["auth", "status"] : ["login", "status"] }
    /// One line that installs the official command-line app when it is missing (run by the app itself, not typed by the person).
    var installScript: String {
        self == .claude ? "curl -fsSL https://claude.ai/install.sh | bash"
                        : "if command -v npm >/dev/null 2>&1; then npm install -g @openai/codex --prefix \"$HOME/.local\"; elif command -v brew >/dev/null 2>&1; then brew install codex; else echo 'Install Node.js or Homebrew first' >&2; exit 1; fi"
    }
    var arguments: [String] { self == .claude ? ["-p", "--output-format", "text"] : ["exec", "--skip-git-repo-check", "-"] }
}

enum PromptCLI {
    /// Where the command-line app is installed, or nil. Checks the usual folders first, then asks a login shell (finds nvm and custom paths).
    static func locate(_ name: String) -> String? {
        let home = NSHomeDirectory()
        let folders = ["\(home)/.claude/local", "\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.npm-global/bin", "\(home)/.bun/bin"]
        for folder in folders where FileManager.default.isExecutableFile(atPath: folder + "/" + name) { return folder + "/" + name }
        let found = run("/bin/zsh", ["-lc", "command -v \(name)"], input: nil, timeout: 6)
        let path = found.out.split(separator: "\n").last.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
        return found.code == 0 && path.hasPrefix("/") && FileManager.default.isExecutableFile(atPath: path) ? path : nil
    }

    private final class Box: @unchecked Sendable { var data = Data() }

    static func run(_ path: String, _ args: [String], input: String?, timeout: TimeInterval) -> (code: Int32, out: String, err: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        var env = ProcessInfo.processInfo.environment
        let extra = ["/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.local/bin", NSHomeDirectory() + "/.claude/local"]
        env["PATH"] = (extra + (env["PATH"] ?? "").split(separator: ":").map(String.init)).joined(separator: ":")
        process.environment = env
        let stdout = Pipe(), stderr = Pipe(), stdin = Pipe()
        process.standardOutput = stdout; process.standardError = stderr; process.standardInput = stdin
        do { try process.run() } catch { return (-1, "", error.localizedDescription) }
        if let input { stdin.fileHandleForWriting.write(Data(input.utf8)) }
        try? stdin.fileHandleForWriting.close()
        let outBox = Box(), errBox = Box(), group = DispatchGroup()
        group.enter(); DispatchQueue.global().async { outBox.data = stdout.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        group.enter(); DispatchQueue.global().async { errBox.data = stderr.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        if group.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            return (-2, "", "It took longer than \(Int(timeout)) seconds, so it was stopped.")
        }
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: outBox.data, as: UTF8.self), String(decoding: errBox.data, as: UTF8.self))
    }
}

@MainActor final class PromptSubscriptionModel: ObservableObject {
    @Published var engine: PromptSubscription { didSet { UserDefaults.standard.set(engine.rawValue, forKey: "keydoPromptEngine"); answer = ""; error = "" } }
    @Published var paths: [PromptSubscription: String] = [:]
    @Published var checking = true
    @Published var busy = false
    @Published var answer = ""
    @Published var error = ""
    @Published var signedIn: Set<PromptSubscription> = []
    @Published var connecting = false
    @Published var step = ""

    init() { engine = PromptSubscription(rawValue: UserDefaults.standard.string(forKey: "keydoPromptEngine") ?? "") ?? .claude }

    var connected: Bool { paths[engine] != nil && signedIn.contains(engine) }

    /// The last check, kept for the whole session, so the Prompt Builder does not show "Checking" again on every visit.
    private static var lastCheck: (paths: [PromptSubscription: String], signedIn: Set<PromptSubscription>, at: Date)?

    func check() {
        if let last = Self.lastCheck, Date().timeIntervalSince(last.at) < 600 {
            paths = last.paths; signedIn = last.signedIn; checking = false
            return
        }
        checking = true
        Task.detached {
            // Both apps are checked at the same time, so the wait is the slower one instead of both added up.
            let checked = await withTaskGroup(of: (PromptSubscription, String?, Bool).self, returning: [(PromptSubscription, String?, Bool)].self) { group in
                for item in PromptSubscription.allCases {
                    group.addTask {
                        guard let path = PromptCLI.locate(item.command) else { return (item, nil, false) }
                        return (item, path, PromptCLI.run(path, item.statusArguments, input: nil, timeout: 15).code == 0)
                    }
                }
                var all: [(PromptSubscription, String?, Bool)] = []
                for await one in group { all.append(one) }
                return all
            }
            var found: [PromptSubscription: String] = [:]
            var ok: Set<PromptSubscription> = []
            for (item, path, good) in checked {
                if let path { found[item] = path }
                if good { ok.insert(item) }
            }
            let result = found, good = ok
            await MainActor.run {
                self.paths = result; self.signedIn = good; self.checking = false
                Self.lastCheck = (result, good, Date())
            }
        }
    }

    /// One tap: installs the official app if it is missing, then opens the vendor's own sign-in page in the browser. The person only approves there.
    func connect() {
        guard !connecting else { return }
        let item = engine
        connecting = true; error = ""
        Task.detached {
            var path = PromptCLI.locate(item.command)
            if path == nil {
                await MainActor.run { self.step = "Getting \(item.title) ready\u{2026}" }
                let install = PromptCLI.run("/bin/zsh", ["-lc", item.installScript], input: nil, timeout: 300)
                path = PromptCLI.locate(item.command)
                if path == nil {
                    let why = (install.err.isEmpty ? install.out : install.err).trimmingCharacters(in: .whitespacesAndNewlines)
                    await MainActor.run { self.connecting = false; self.step = ""; self.error = "Could not set up \(item.title) automatically. " + String(why.suffix(240)) }
                    return
                }
            }
            await MainActor.run { self.step = "Approve in the browser window that opened\u{2026}" }
            let login = PromptCLI.run(path!, item.loginArguments, input: nil, timeout: 300)
            let ok = PromptCLI.run(path!, item.statusArguments, input: nil, timeout: 15).code == 0
            await MainActor.run {
                self.connecting = false; self.step = ""
                if let path { self.paths[item] = path }
                Self.lastCheck = nil; if ok || login.code == 0 { self.signedIn.insert(item) } else { self.error = "\(item.title) was not approved. Press Connect to try again." }
            }
        }
    }

    func ask(_ prompt: String) {
        guard let path = paths[engine], !busy else { return }
        let item = engine, args = engine.arguments
        busy = true; answer = ""; error = ""
        Task.detached {
            let result = PromptCLI.run(path, args, input: prompt, timeout: 180)
            await MainActor.run {
                self.busy = false
                guard self.engine == item else { return }
                let text = result.out.trimmingCharacters(in: .whitespacesAndNewlines)
                if result.code == 0, !text.isEmpty { self.answer = text; return }
                let problem = (result.err.isEmpty ? result.out : result.err).trimmingCharacters(in: .whitespacesAndNewlines)
                let lower = problem.lowercased()
                if lower.contains("login") || lower.contains("log in") || lower.contains("sign in") || lower.contains("auth") || lower.contains("credential") {
                    self.signedIn.remove(item); Self.lastCheck = nil; self.error = "\(item.title) needs you to approve again. Press Connect."
                } else {
                    self.error = problem.isEmpty ? "\(item.title) gave no answer." : String(problem.suffix(500))
                }
            }
        }
    }
}

struct PromptSubscriptionCard: View {
    var prompt: String
    var onUse: (String) -> Void
    @StateObject private var model = PromptSubscriptionModel()

    private var canAsk: Bool { !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Label("Ask here with your subscription", systemImage: "sparkles").font(KeyDoType.rowTitle).foregroundStyle(Butter.cocoa)
                Spacer()
                KDSegmentedPicker(selection: $model.engine, options: PromptSubscription.allCases.map { KDSegmentOption(value: $0, title: "\($0.title)", icon: nil) }).labelsHidden().frame(width: 190)
            }
            if model.checking {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Checking for \(model.engine.title) on this Mac\u{2026}").font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
                }
                .transition(.opacity)
            } else if model.connected {
                HStack(spacing: 10) {
                    Button { model.ask(prompt) } label: { Label(model.busy ? "Asking\u{2026}" : "Ask \(model.engine.title)", systemImage: "paperplane.fill") }
                        .buttonStyle(.kdProminent).tint(Butter.coral).disabled(!canAsk || model.busy)
                    if model.busy { ProgressView().controlSize(.small) }
                    Text("Uses your \(model.engine.title) account. No API key. Attached files are not sent this way.").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                }
            } else {
                HStack(spacing: 10) {
                    Button { model.connect() } label: { Label(model.connecting ? "Connecting\u{2026}" : "Connect \(model.engine.title)", systemImage: "link") }
                        .buttonStyle(.kdProminent).tint(Butter.coral).disabled(model.connecting)
                    if model.connecting { ProgressView().controlSize(.small) }
                    Text(model.step.isEmpty ? "One tap. Your browser opens, you approve, and it works here with your subscription." : model.step)
                        .font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                }
            }
            if !model.error.isEmpty { Text(model.error).font(KeyDoType.small).foregroundStyle(.red).textSelection(.enabled) }
            if !model.answer.isEmpty {
                ScrollView { Text(model.answer).font(KeyDoType.body).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10) }
                    .frame(maxHeight: 280)
                    .background(Butter.surface.opacity(0.8), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                HStack(spacing: 8) {
                    Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(model.answer, forType: .string) } label: { Label("Copy answer", systemImage: "doc.on.doc") }.buttonStyle(.kdBordered).controlSize(.small)
                    Button { onUse(model.answer) } label: { Label("Use as prompt", systemImage: "arrow.uturn.left") }.buttonStyle(.kdBordered).controlSize(.small)
                }
            }
        }
        .padding(12)
        .background(Butter.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Butter.cocoa.opacity(0.1), lineWidth: 0.5))
        .onAppear { model.check() }
    }
}
