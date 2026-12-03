// EzMeBrowserVoice.swift
// One voice button, everywhere. When the cursor is in a text box on a web page in the KeyDo browser
// (the browser window, this window, or the side panel), the spoken words are typed into that box.
// "enter" presses Enter, "clear all" empties the box, "scroll down / up" moves the page, "next field" / "previous field" moves the cursor.
// When the cursor is not in a text box on a page, voice behaves as before (shortcuts, "open ...", the preview, and so on).
// Nothing here touches the key tap: the page is read and typed into with a small script, no keys are swallowed.

import SwiftUI
import AppKit
import WebKit

@MainActor
enum BrowserVoice {
    private enum Op { case type(String), enter, clear, scroll(Int), field(Int) }

    // MARK: Finding the page

    /// Web pages that are really on screen in the front window, the one holding the cursor first, then the biggest.
    static func visibleWebViews() -> [WKWebView] {
        guard let window = NSApp.keyWindow, !(window is NSPanel), let root = window.contentView else { return [] }
        var found: [WKWebView] = []
        func walk(_ view: NSView) {
            if let web = view as? WKWebView {
                if web.window != nil, !web.isHiddenOrHasHiddenAncestor, web.bounds.width > 80, web.bounds.height > 80, isOnTop(web, in: window) { found.append(web) }
                return
            }
            view.subviews.forEach(walk)
        }
        walk(root)
        func focused(_ web: WKWebView) -> Bool {
            var view = window.firstResponder as? NSView
            while let current = view { if current === web { return true }; view = current.superview }
            return false
        }
        return found.sorted { a, b in
            let fa = focused(a), fb = focused(b)
            if fa != fb { return fa }
            return a.bounds.width * a.bounds.height > b.bounds.width * b.bounds.height
        }
    }

    /// A page kept alive behind another screen must not hear the voice.
    private static func isOnTop(_ web: WKWebView, in window: NSWindow) -> Bool {
        guard let content = window.contentView else { return false }
        let centre = web.convert(NSPoint(x: web.bounds.midX, y: web.bounds.midY), to: nil)
        let frameView = content.superview ?? content
        guard let hit = frameView.hitTest(frameView.convert(centre, from: nil)) else { return false }
        var view: NSView? = hit
        while let current = view { if current === web { return true }; view = current.superview }
        return false
    }

    static var hasVisibleWebView: Bool { !visibleWebViews().isEmpty }

    // MARK: Hearing

    /// Returns true when the words were typed or acted on in a page text box. False means "not mine": the normal voice handling goes on.
    /// True when the cursor is inside a web page, so voice should type into the page.
    static var pageHasFocus: Bool {
        var view = NSApp.keyWindow?.firstResponder as? NSView
        while let current = view {
            if current is WKWebView { return true }
            view = current.superview
        }
        return false
    }

    /// Starts the one KeyDo microphone for typing into the page. It never opens a second recogniser.
    static func startDictation() {
        let voice = KeyDoVoice.shared
        voice.suspended = false
        if voice.phase == .off { voice.start(.app, yielding: false) }
    }

    static func handle(_ words: [String]) async -> Bool {
        guard let ops = parse(words), !ops.isEmpty else { return false }
        var target: WKWebView?
        for web in visibleWebViews() {
            if let answer = await run(web, "(function(){var e=kdActive();return kdEditable(e)?'yes':'no'})()"), answer == "yes" { target = web; break }
        }
        guard let web = target else { return false }
        for op in ops {
            switch op {
            case .type(let text): _ = await run(web, "kdType(\(literal(text)))")
            case .enter: _ = await run(web, "kdEnter()")
            case .clear: _ = await run(web, "kdClear()")
            case .scroll(let direction): _ = await run(web, "kdScroll(\(direction))")
            case .field(let direction): _ = await run(web, "kdField(\(direction))")
            }
        }
        return true
    }

    private static func parse(_ words: [String]) -> [Op]? {
        var ops: [Op] = []
        var text: [String] = []
        func flush() { if !text.isEmpty { ops.append(.type(compose(text))); text = [] } }
        var index = 0
        while index < words.count {
            let pair = index + 1 < words.count ? [words[index], words[index + 1]] : []
            if pair == ["next", "field"] { flush(); ops.append(.field(1)); index += 2; continue }
            if pair == ["previous", "field"] || pair == ["back", "field"] { flush(); ops.append(.field(-1)); index += 2; continue }
            if let (command, length) = VoiceGrammar.match(words, at: index) {
                switch command {
                case .enter: flush(); ops.append(.enter)
                case .clear: flush(); ops.append(.clear)
                case .scrollDown: flush(); ops.append(.scroll(1))
                case .scrollUp: flush(); ops.append(.scroll(-1))
                case .nextItem, .previousItem: text += Array(words[index..<(index + length)])
                default: return nil   // start, pause, stop, open popup, fill form: the normal voice handling
                }
                index += length
                continue
            }
            text.append(words[index])
            index += 1
        }
        flush()
        return ops
    }

    /// Spoken words to written text: capital letters after a full stop, "comma", "full stop", "question mark", "new line".
    private static func compose(_ words: [String]) -> String {
        var out = ""
        var capitalise = false
        var index = 0
        func word(_ raw: String) -> String {
            var value = raw
            if value == "i" { value = "I" } else if value.hasPrefix("i'") { value = "I" + value.dropFirst() }
            if capitalise, let first = value.first { value = first.uppercased() + value.dropFirst(); capitalise = false }
            return value
        }
        while index < words.count {
            let w = words[index]
            let next = index + 1 < words.count ? words[index + 1] : ""
            if w == "comma" { out += ","; index += 1 }
            else if w == "period" || (w == "full" && next == "stop") { out += "."; capitalise = true; index += (w == "period" ? 1 : 2) }
            else if w == "question" && next == "mark" { out += "?"; capitalise = true; index += 2 }
            else if w == "exclamation" && (next == "mark" || next == "point") { out += "!"; capitalise = true; index += 2 }
            else if w == "colon" { out += ":"; index += 1 }
            else if w == "semicolon" { out += ";"; index += 1 }
            else if w == "new" && (next == "line" || next == "paragraph") { out += "\n"; capitalise = true; index += 2 }
            else {
                if !out.isEmpty && !out.hasSuffix("\n") { out += " " }
                out += word(w)
                index += 1
            }
        }
        return out
    }

    // MARK: The page script

    private static func literal(_ text: String) -> String {
        guard let data = try? JSONEncoder().encode(text), let string = String(data: data, encoding: .utf8) else { return "\"\"" }
        return string
    }

    private static func run(_ web: WKWebView, _ call: String) async -> String? {
        let source = "(function(){" + helpers + "return String(" + call + ");})()"
        return await withCheckedContinuation { continuation in
            web.evaluateJavaScript(source) { value, _ in continuation.resume(returning: value as? String) }
        }
    }

    private static let helpers = #"""
    function kdActive(){var e=document.activeElement;for(var i=0;i<6&&e;i++){if(e.shadowRoot&&e.shadowRoot.activeElement){e=e.shadowRoot.activeElement;continue}
      if(e.tagName==='IFRAME'||e.tagName==='FRAME'){try{var d=e.contentDocument;if(d&&d.activeElement&&d.activeElement!==d.body){e=d.activeElement;continue}}catch(x){}}break}return e}
    function kdEditable(e){if(!e)return false;if(e.isContentEditable)return true;var t=e.tagName;
      if(t==='TEXTAREA')return !e.readOnly&&!e.disabled;
      if(t==='INPUT')return !/^(button|checkbox|radio|submit|reset|file|image|range|color|hidden)$/i.test(e.type||'text')&&!e.readOnly&&!e.disabled;return false}
    function kdIsField(e){return e&&(e.tagName==='INPUT'||e.tagName==='TEXTAREA')}
    function kdSetValue(e,v){var proto=e.tagName==='INPUT'?HTMLInputElement.prototype:HTMLTextAreaElement.prototype;
      Object.getOwnPropertyDescriptor(proto,'value').set.call(e,v);e.dispatchEvent(new Event('input',{bubbles:true}))}
    function kdType(t){var e=kdActive();if(!kdEditable(e))return 'none';var doc=e.ownerDocument,before='';
      if(kdIsField(e)){try{before=e.value.slice(0,e.selectionStart)}catch(x){before=e.value||''}}
      else{var s=doc.defaultView.getSelection();if(s&&s.anchorNode&&s.anchorNode.nodeType===3)before=s.anchorNode.textContent.slice(0,s.anchorOffset)}
      var tt=t;
      if(before.length>0&&!/\s$/.test(before)&&!/^[,.;:!?\n]/.test(tt))tt=' '+tt;
      var plain=before.replace(/[ \t]+$/,'');
      if(plain.length===0||/[.!?]$/.test(plain)||/\n$/.test(before))tt=tt.replace(/^(\s*)([a-z])/,function(m,a,b){return a+b.toUpperCase()});
      var ok=false;try{ok=doc.execCommand('insertText',false,tt)}catch(x){}
      if(!ok&&kdIsField(e)){var st=e.selectionStart,en=e.selectionEnd;kdSetValue(e,e.value.slice(0,st)+tt+e.value.slice(en));e.selectionStart=e.selectionEnd=st+tt.length;ok=true}
      return ok?'ok':'fail'}
    function kdEnter(){var e=kdActive();if(!e)return 'none';
      var o={key:'Enter',code:'Enter',keyCode:13,which:13,bubbles:true,cancelable:true,composed:true};
      var go=e.dispatchEvent(new KeyboardEvent('keydown',o));
      e.dispatchEvent(new KeyboardEvent('keypress',o));e.dispatchEvent(new KeyboardEvent('keyup',o));
      if(go){if(e.tagName==='INPUT'){var f=e.form;if(f){if(f.requestSubmit)f.requestSubmit();else f.submit()}}
        else if(e.tagName==='TEXTAREA'||e.isContentEditable){try{e.ownerDocument.execCommand('insertParagraph')}catch(x){}}}
      return 'ok'}
    function kdClear(){var e=kdActive();if(!kdEditable(e))return 'none';var doc=e.ownerDocument;
      if(kdIsField(e)){e.select();var ok=false;try{ok=doc.execCommand('delete')}catch(x){}if(!ok||e.value!=='')kdSetValue(e,'')}
      else{try{doc.execCommand('selectAll');doc.execCommand('delete')}catch(x){}}
      return 'ok'}
    function kdScroll(d){window.scrollBy({top:d*window.innerHeight*0.8,behavior:'smooth'});return 'ok'}
    function kdField(d){var e=kdActive();
      var list=Array.prototype.filter.call(document.querySelectorAll('input:not([type=hidden]):not([disabled]),textarea:not([disabled]),select:not([disabled]),[contenteditable=""],[contenteditable="true"]'),function(n){return n.offsetParent!==null||n===e});
      var i=list.indexOf(e);var n=list[i<0?(d>0?0:list.length-1):i+d];if(!n)return 'none';n.focus();try{n.scrollIntoView({block:'center',behavior:'smooth'})}catch(x){}return 'ok'}
    """#
}

/// The same mic capsule as the preview, for the browser window. Starts and stops the one KeyDo voice.
struct BrowserVoiceButton: View {
    var body: some View {
        PreviewVoiceButton(action: {
            let voice = KeyDoVoice.shared
            if voice.phase != .off { voice.stop() } else { voice.start(.app, yielding: false) }
        }, hint: "Voice. Click in a text box on a page and speak to type there. Say: enter, clear all, scroll down, next field, stop listening.")
    }
}
