import SwiftUI
import UIKit

/// The KeyDo keyboard. It types like a normal keyboard, suggests your shortcuts as you type,
/// and has a Features panel for sending text to other apps, dictating, and more.
final class KeyboardViewController: UIInputViewController, KeyboardHost {
    private let model = KeyboardModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        ZervaFonts.register()
        model.vc = self

        let hosting = UIHostingController(rootView: KeyboardRootView(model: model))
        hosting.overrideUserInterfaceStyle = .dark
        hosting.view.backgroundColor = .clear
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(hosting)
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        hosting.didMove(toParent: self)

        let height = view.heightAnchor.constraint(equalToConstant: 330)
        height.priority = .defaultHigh
        height.isActive = true
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Text dictated in the KeyDo app is waiting here.
        if hasFullAccess, let text = SharedStore.takePendingDictation() {
            textDocumentProxy.insertText(text)
        }
        model.reload()
        model.refresh()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        model.refresh()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        model.refresh()
    }

    // MARK: KeyboardHost

    var textBefore: String { textDocumentProxy.documentContextBeforeInput ?? "" }
    var selectedText: String? { textDocumentProxy.selectedText }

    func insert(_ text: String) {
        textDocumentProxy.insertText(text)
    }

    func deleteBackward(count: Int) {
        for _ in 0..<max(0, count) { textDocumentProxy.deleteBackward() }
    }

    func copy(_ text: String) {
        UIPasteboard.general.string = text
    }

    func pasteboardText() -> String? {
        hasFullAccess ? UIPasteboard.general.string : nil
    }

    func notify(_ message: String) {
        DispatchQueue.main.async { self.model.notify(message) }
    }

    /// Keyboards cannot call `UIApplication.shared`. This walks the responder chain to the host
    /// application and asks it to open the URL. It is a widely used technique but not an official
    /// API, so every caller has a fallback (copying the text) for when it does not work.
    func open(_ url: URL, completion: @escaping (Bool) -> Void) {
        typealias OpenFunction = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, @convention(block) (Bool) -> Void) -> Void
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        let done: @convention(block) (Bool) -> Void = { ok in
            DispatchQueue.main.async { completion(ok) }
        }
        var responder: UIResponder? = self
        while let current = responder {
            if current.isKind(of: UIApplication.self), current.responds(to: selector),
               let implementation = current.method(for: selector) {
                let function = unsafeBitCast(implementation, to: OpenFunction.self)
                function(current, selector, url as NSURL, NSDictionary(), done)
                return
            }
            responder = current.next
        }
        completion(false)
    }

    // MARK: Used by the UI

    func nextKeyboard() {
        advanceToNextInputMode()
    }
}
