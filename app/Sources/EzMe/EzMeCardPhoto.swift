// EzMeCardPhoto.swift
// The best photo of somebody, found on this Mac, and a card made with it. It looks at the picture in Contacts and at the photos of that person in
// My Files (when people were named there). Apple's Vision judges sharpness and the face. Nothing leaves the Mac, and no permission is asked for here:
// what is not allowed yet is left out.
import AppKit
import Contacts
import Vision
import CoreImage

@MainActor enum KDBestPhoto {
    struct Found { var address: String; var face: [Double] }

    /// "Olivia" and "Olivia Carter" are the same person here; "Liv" is not.
    nonisolated static func same(_ wanted: String, _ name: String) -> Bool {
        func words(_ text: String) -> [String] { text.lowercased().folding(options: .diacriticInsensitive, locale: nil).split { !$0.isLetter && !$0.isNumber }.map(String.init) }
        let a = words(wanted), b = words(name)
        guard let first = a.first, first.count > 1, let other = b.first, first == other else { return false }
        return a.count < 2 || b.count < 2 || a.last == b.last
    }

    static func find(_ name: String) async -> Found? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        var paths: [String] = []
        for person in FaceIndex.shared.people where same(clean, person.name) { paths += FaceIndex.shared.paths(for: person.id) }
        let list = paths, allowed = CNContactStore.authorizationStatus(for: .contacts) == .authorized
        return await Task.detached(priority: .userInitiated) { () -> Found? in
            var files = list.map { URL(fileURLWithPath: $0) }.filter { FileManager.default.isReadableFile(atPath: $0.path) }
            files.sort { (stamp($0) ?? .distantPast) > (stamp($1) ?? .distantPast) }
            var best: (score: Double, url: URL)?
            for url in files.prefix(40) { let points = score(url); if points > (best?.score ?? 0.25) { best = (points, url) } }
            if let best, let address = KDCard.dataAddress(best.url) { return Found(address: address, face: await KDCard.findFace(best.url)) }
            guard allowed, let data = contact(clean) else { return nil }
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("KeyDo-" + UUID().uuidString + ".jpg")
            defer { try? FileManager.default.removeItem(at: file) }
            guard (try? data.write(to: file)) != nil, let address = KDCard.dataAddress(file) else { return nil }
            return Found(address: address, face: await KDCard.findFace(file))
        }.value
    }
    nonisolated private static func stamp(_ url: URL) -> Date? { (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate }

    /// How good the face on a picture is, from 0 to 1. One clear face is better than a group.
    nonisolated private static func score(_ url: URL) -> Double {
        let ask = VNDetectFaceCaptureQualityRequest()
        try? VNImageRequestHandler(url: url, options: [:]).perform([ask])
        let faces = ask.results ?? []
        guard let big = faces.max(by: { $0.boundingBox.width < $1.boundingBox.width }), big.boundingBox.width > 0.06 else { return 0 }
        let size = min(1, Double(big.boundingBox.width) / 0.3)
        return Double(big.faceCaptureQuality ?? 0.3) * (0.6 + 0.4 * size) * (faces.count == 1 ? 1 : 0.55)
    }
    nonisolated private static func contact(_ name: String) -> Data? {
        let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactImageDataAvailableKey, CNContactImageDataKey] as [CNKeyDescriptor]
        let first = name.split(separator: " ").first.map(String.init) ?? name
        let people = (try? CNContactStore().unifiedContacts(matching: CNContact.predicateForContacts(matchingName: first), keysToFetch: keys)) ?? []
        // Two people with the same first name: no guess.
        let fit = people.filter { same(name, $0.givenName + " " + $0.familyName) }
        return fit.count == 1 && fit[0].imageDataAvailable ? fit[0].imageData : nil
    }

    /// The person without the background, for the sticker. Empty when nothing stands out.
    nonisolated static func cutOut(_ address: String) async -> String {
        await Task.detached(priority: .userInitiated) { () -> String in
            guard let comma = address.firstIndex(of: ","), let data = Data(base64Encoded: String(address[address.index(after: comma)...])), let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return "" }
            let ask = VNGenerateForegroundInstanceMaskRequest(), handler = VNImageRequestHandler(cgImage: image, options: [:])
            guard (try? handler.perform([ask])) != nil, let found = ask.results?.first, !found.allInstances.isEmpty, let buffer = try? found.generateMaskedImage(ofInstances: found.allInstances, from: handler, croppedToInstancesExtent: true) else { return "" }
            let made = CIImage(cvPixelBuffer: buffer)
            guard made.extent.width > 80, let drawn = CIContext().createCGImage(made, from: made.extent), let png = NSBitmapImageRep(cgImage: drawn).representation(using: .png, properties: [:]) else { return "" }
            return "data:image/png;base64," + png.base64EncodedString()
        }.value
    }
}

extension KDCard {
    /// These are made for a photo. Flowers stand in when there is none.
    static let withPhoto: Set<String> = ["bloom", "booth", "cover", "sticker", "marker"]
    /// Certificates are landscape and have designs of their own.
    static let certificates: [Choice] = [Choice(id: "certseal", title: "Gold seal"), Choice(id: "certposter", title: "Big smile"), Choice(id: "certribbon", title: "Ribbon")]
    var isCertificate: Bool { occasion == "certificate" }
    /// What can be chosen for this card, and the one that is drawn: a birthday design never ends up on a certificate.
    var choices: [Choice] { isCertificate ? KDCard.certificates : KDCard.shown }
    var drawn: String { choices.contains { $0.id == design } ? design : choices[0].id }

    /// "Certificate for Olivia Carter for finishing the design course, from Clara". Nil when no certificate was asked for.
    static func certificate(_ spoken: String) -> KDCard? {
        let text = spoken.trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        guard let rule = try? NSRegularExpression(pattern: "^(?:please )?(?:(?:make|create|design|write|give)(?: me)? )?(?:an? |the )?(?:award |course |thank you )?certificate(?: of [a-z]+)?(?: (?:for|to) (.+?))?(?: (for|because|as|who) (.+?))?(?:,? (?:from|signed by|by) ([^,]{2,40}))?$", options: .caseInsensitive), let hit = rule.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        func part(_ at: Int) -> String { Range(hit.range(at: at), in: text).map { String(text[$0]).trimmingCharacters(in: CharacterSet(charactersIn: " ,")) } ?? "" }
        var card = KDCard()
        card.occasion = "certificate"; card.design = "certseal"; card.size = "wide"
        card.name = part(1).split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        if !part(3).isEmpty { card.message = (part(2).lowercased() == "because" ? "because " : part(2).lowercased() + " ") + part(3) }
        card.from = part(4).split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        return card
    }
    /// Photo cards first in every list. The numbers in \\hbd-Name-3 keep their old meaning.
    static var shown: [Choice] { designs.filter { ["bloom", "sticker", "cover", "booth"].contains($0.id) } + designs.filter { !["bloom", "sticker", "cover", "booth"].contains($0.id) } }
    mutating func use(_ found: KDBestPhoto.Found, cut: String) {
        photo = found.address; face = found.face; self.cut = cut
        if !KDCard.withPhoto.contains(design) { design = "bloom" }
    }
    mutating func noPhoto() { photo = ""; face = []; cut = "" }
}
