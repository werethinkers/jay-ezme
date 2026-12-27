// KeyDo My Files: group photos by the people in them, so a person's photos can be shown together.
// Everything runs on this Mac with Apple's Vision framework. Nothing is uploaded. This groups faces by how alike
// they look; it is not exact face recognition, so people can be renamed and merged.
import SwiftUI
import AppKit
import Vision
import ImageIO

struct FacePerson: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var mean: [Float]
    var count: Int
    var thumb: Data?
}

private struct FaceFile: Codable { var modified: Double; var persons: [String] }
private struct FaceStore: Codable { var people: [FacePerson]; var files: [String: FaceFile] }

private struct FaceFound: Sendable { var vector: [Float]; var thumb: Data? }

@MainActor
final class FaceIndex: ObservableObject {
    static let shared = FaceIndex()
    static let thresholdKey = "keydoFaceThreshold"

    @Published var people: [FacePerson] = []
    @Published var scanning = false
    @Published var progress = ""
    /// How alike two faces must look to be grouped as one person (0.60 loose to 0.95 strict).
    @Published var threshold: Double = (UserDefaults.standard.object(forKey: FaceIndex.thresholdKey) as? Double) ?? 0.80 {
        didSet { UserDefaults.standard.set(threshold, forKey: FaceIndex.thresholdKey) }
    }

    private var files: [String: FaceFile] = [:]
    private var task: Task<Void, Never>?

    private static var storeURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("KeyDoDev", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("FaceIndex.json")
    }

    init() {
        if let data = try? Data(contentsOf: FaceIndex.storeURL), let store = try? JSONDecoder().decode(FaceStore.self, from: data) {
            people = store.people
            files = store.files
        }
    }

    private func save() {
        let store = FaceStore(people: people, files: files)
        if let data = try? JSONEncoder().encode(store) { try? data.write(to: FaceIndex.storeURL, options: .atomic) }
    }

    // MARK: Use

    func paths(for personID: String) -> Set<String> {
        Set(files.filter { $0.value.persons.contains(personID) }.map { $0.key })
    }

    func rename(_ id: String, to name: String) {
        guard let at = people.firstIndex(where: { $0.id == id }) else { return }
        people[at].name = name
        save()
    }

    /// Moves everything of `from` into `into` (they are the same person).
    func merge(_ from: String, into: String) {
        guard from != into, let a = people.firstIndex(where: { $0.id == from }), let b = people.firstIndex(where: { $0.id == into }) else { return }
        let source = people[a], total = people[b].count + source.count
        var mean = people[b].mean
        if mean.count == source.mean.count {
            for i in mean.indices { mean[i] = (people[b].mean[i] * Float(people[b].count) + source.mean[i] * Float(source.count)) / Float(max(total, 1)) }
        }
        people[b].mean = FaceIndex.unit(mean)
        people[b].count = total
        var updated = files
        for (key, file) in files { updated[key] = FaceFile(modified: file.modified, persons: file.persons.map { $0 == from ? into : $0 }) }
        files = updated
        people.remove(at: a)
        save()
    }

    func deleteAll() {
        task?.cancel()
        people = []; files = [:]; progress = ""; scanning = false
        try? FileManager.default.removeItem(at: FaceIndex.storeURL)
    }

    func stop() { task?.cancel() }

    // MARK: Scan

    static let imageTypes: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tiff", "tif"]

    func scan(folder: URL) {
        guard !scanning else { return }
        let urls = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? [])
            .filter { FaceIndex.imageTypes.contains($0.pathExtension.lowercased()) }
        var todo: [(URL, Double)] = []
        for url in urls {
            let stamp = ((try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast).timeIntervalSince1970
            if files[url.path]?.modified == stamp { continue }
            todo.append((url, stamp))
        }
        if todo.isEmpty { progress = urls.isEmpty ? "No pictures in this folder." : "Already scanned. Nothing new."; return }
        let limited = Array(todo.prefix(1500))
        scanning = true
        task = Task { [weak self] in
            for (i, item) in limited.enumerated() {
                guard let self, !Task.isCancelled else { break }
                self.progress = "Looking at picture \(i + 1) of \(limited.count)\u{2026}"
                let url = item.0
                let found = await Task.detached(priority: .utility) { FaceIndex.analyse(url) }.value
                var ids: [String] = []
                for face in found { ids.append(self.assign(face)) }
                self.files[url.path] = FaceFile(modified: item.1, persons: ids)
                if i % 25 == 24 { self.save() }
            }
            guard let self else { return }
            self.save()
            self.scanning = false
            self.progress = todo.count > limited.count ? "Scanned 1,500 pictures. Press Scan again for the rest." : "Done. \(self.people.count) people found."
        }
    }

    private func assign(_ face: FaceFound) -> String {
        var best: Float = -1, at = -1
        for (i, person) in people.enumerated() where person.mean.count == face.vector.count {
            let score = FaceIndex.dot(person.mean, face.vector)
            if score > best { best = score; at = i }
        }
        if at >= 0 && Double(best) >= threshold {
            let n = Float(people[at].count)
            var mean = people[at].mean
            for i in mean.indices { mean[i] = (mean[i] * n + face.vector[i]) / (n + 1) }
            people[at].mean = FaceIndex.unit(mean)
            people[at].count += 1
            return people[at].id
        }
        let person = FacePerson(id: UUID().uuidString, name: "Person \(people.count + 1)", mean: face.vector, count: 1, thumb: face.thumb)
        people.append(person)
        return person.id
    }

    // MARK: Vision (runs off the main thread)

    nonisolated private static func dot(_ a: [Float], _ b: [Float]) -> Float {
        var sum: Float = 0
        for i in 0..<min(a.count, b.count) { sum += a[i] * b[i] }
        return sum
    }

    nonisolated private static func unit(_ v: [Float]) -> [Float] {
        let length = dot(v, v).squareRoot()
        return length > 0 ? v.map { $0 / length } : v
    }

    nonisolated private static func analyse(_ url: URL) -> [FaceFound] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return [] }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1600]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return [] }
        let detect = VNDetectFaceRectanglesRequest()
        do { try VNImageRequestHandler(cgImage: image, options: [:]).perform([detect]) } catch { return [] }
        let width = CGFloat(image.width), height = CGFloat(image.height)
        var out: [FaceFound] = []
        for face in detect.results ?? [] {
            let box = face.boundingBox
            if box.width < 0.04 { continue }
            var rect = CGRect(x: box.minX * width, y: (1 - box.maxY) * height, width: box.width * width, height: box.height * height)
            rect = rect.insetBy(dx: -rect.width * 0.25, dy: -rect.height * 0.25).intersection(CGRect(x: 0, y: 0, width: width, height: height))
            guard !rect.isEmpty, let crop = image.cropping(to: rect.integral) else { continue }
            let request = VNGenerateImageFeaturePrintRequest()
            do { try VNImageRequestHandler(cgImage: crop, options: [:]).perform([request]) } catch { continue }
            guard let observation = request.results?.first, observation.elementType == .float else { continue }
            let count = observation.elementCount
            var vector = [Float](repeating: 0, count: count)
            observation.data.withUnsafeBytes { raw in
                let floats = raw.bindMemory(to: Float.self)
                for i in 0..<min(count, floats.count) { vector[i] = floats[i] }
            }
            out.append(FaceFound(vector: unit(vector), thumb: thumbnail(crop)))
        }
        return out
    }

    nonisolated private static func thumbnail(_ crop: CGImage) -> Data? {
        guard let context = CGContext(data: nil, width: 96, height: 96, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .medium
        context.draw(crop, in: CGRect(x: 0, y: 0, width: 96, height: 96))
        guard let small = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: small).representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }
}

/// The People button in My Files: scan the folder, then show only one person's pictures.
struct FacePeopleButton: View {
    @ObservedObject var model: FinderModel
    @ObservedObject private var index = FaceIndex.shared
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: {
            Label(model.facePerson.isEmpty ? "People" : "People: " + model.facePerson, systemImage: "person.crop.rectangle.stack")
                .foregroundStyle(model.facePerson.isEmpty ? Butter.cocoa : Butter.coralInk)
        }
        .buttonStyle(.kdPress)
        .help("Group the pictures in this folder by the person in them")
        .popover(isPresented: $open, arrowEdge: .bottom) { panel }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("People in your pictures").font(KeyDoType.section).foregroundStyle(Butter.cocoa)
            Text("KeyDo looks at the pictures in this folder on your Mac and groups the faces that look alike. Nothing is uploaded. It can mix up or split people, so rename and merge them.")
                .font(KeyDoType.small).foregroundStyle(Butter.inkMuted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                if index.scanning {
                    Button { index.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                } else {
                    Button { index.scan(folder: model.current) } label: { Label("Scan this folder", systemImage: "faceid") }.buttonStyle(.kdProminent).tint(Butter.coral)
                }
                if !model.facePerson.isEmpty { Button("Show all pictures") { model.clearFaceFilter() } }
            }
            if !index.progress.isEmpty { Text(index.progress).font(KeyDoType.small).foregroundStyle(Butter.cocoa) }
            HStack {
                Text("Looser").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
                KDSlider(value: $index.threshold, in: 0.6...0.95).frame(width: 150)
                Text("Stricter").font(KeyDoType.caption).foregroundStyle(Butter.inkMuted)
            }
            .help("How alike two faces must look to count as one person. Applies to the next scan.")
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if index.people.isEmpty { Text("No one yet. Press Scan this folder.").font(KeyDoType.body).foregroundStyle(Butter.inkMuted) }
                    ForEach(index.people.sorted { $0.count > $1.count }) { person in row(person) }
                }
            }
            .frame(width: 380, height: 260)
            Button(role: .destructive) { model.clearFaceFilter(); index.deleteAll() } label: { Label("Delete all face data", systemImage: "trash") }.buttonStyle(.kdBorderless)
        }
        .padding(16)
        .background(Butter.cream)
        .environment(\.colorScheme, .light)
    }

    private func row(_ person: FacePerson) -> some View {
        HStack(spacing: 8) {
            if let data = person.thumb, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFill().frame(width: 40, height: 40).clipShape(Circle())
            } else {
                Circle().fill(Butter.honey).frame(width: 40, height: 40)
            }
            TextField("Name", text: Binding(get: { person.name }, set: { index.rename(person.id, to: $0) }))
                .textFieldStyle(.plain).font(KeyDoType.body).foregroundStyle(Butter.cocoa)
                .padding(.horizontal, 8).padding(.vertical, 5).background(Butter.surface, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            Text("\(person.count)").font(KeyDoType.small).foregroundStyle(Butter.inkMuted)
            Button("Show") { model.showFaces(of: person.id, name: person.name, paths: index.paths(for: person.id)) }.buttonStyle(.kdBordered)
            Menu("Merge") {
                ForEach(index.people.filter { $0.id != person.id }) { other in
                    Button("Into " + other.name) { index.merge(person.id, into: other.id) }
                }
            }.menuStyle(.borderlessButton).fixedSize().foregroundStyle(Butter.cocoa)
        }
    }
}
