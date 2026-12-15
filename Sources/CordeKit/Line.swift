import Foundation
import Combine

@MainActor
public final class Line: ObservableObject {
    @Published public private(set) var items: [Item] = []

    public var limit: Int {
        didSet { trim() }
    }

    private let saveURL: URL
    private let discard: (URL) -> Void

    public init(saveURL: URL, limit: Int = 15, discard: @escaping (URL) -> Void) {
        self.saveURL = saveURL
        self.limit = limit
        self.discard = discard
        load()
    }

    public var hanging: [Item] {
        items.filter(\.pinned) + items.filter { !$0.pinned }
    }

    public var isEmpty: Bool { items.isEmpty }

    @discardableResult
    public func add(_ item: Item) -> Item? {
        if let file = item.file, items.contains(where: { $0.file?.standardizedFileURL == file.standardizedFileURL }) {
            return nil
        }
        if !item.isFile, let index = items.firstIndex(where: { !$0.isFile && $0.kind == item.kind && $0.text == item.text }) {
            var existing = items.remove(at: index)
            existing.added = item.added
            items.append(existing)
            save()
            return existing
        }
        items.append(item)
        trim()
        save()
        return item
    }

    public func item(_ id: UUID) -> Item? {
        items.first { $0.id == id }
    }

    @discardableResult
    public func remove(_ id: UUID, keepFile: Bool = false) -> Item? {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
        let item = items.remove(at: index)
        if !keepFile { dispose(item) }
        save()
        return item
    }

    public func restore(_ item: Item) {
        guard !items.contains(where: { $0.id == item.id }) else { return }
        let index = items.firstIndex { $0.added > item.added } ?? items.endIndex
        items.insert(item, at: index)
        save()
    }

    public func togglePin(_ id: UUID) {
        guard let item = item(id) else { return }
        setPinned(id, !item.pinned)
    }

    public func setPinned(_ id: UUID, _ pinned: Bool) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].pinned = pinned
        trim()
        save()
    }

    public func touch(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].revision += 1
        items[index].recognized = nil
        save()
    }

    public func setRecognized(_ id: UUID, text: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].recognized = text
        save()
    }

    public func replaceText(_ id: UUID, with text: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].text = text
        save()
    }

    public func clear(includingPinned: Bool = false) {
        let leaving = items.filter { includingPinned || !$0.pinned }
        items.removeAll { includingPinned || !$0.pinned }
        leaving.forEach(dispose)
        save()
    }

    public func matching(_ query: String) -> [Item] {
        hanging.filter { $0.matches(query) }
    }

    public func forgetMissingFiles() {
        let before = items.count
        items.removeAll { item in
            guard let file = item.file else { return false }
            return !FileManager.default.fileExists(atPath: file.path)
        }
        if items.count != before { save() }
    }

    private func trim() {
        let loose = items.filter { !$0.pinned }
        guard loose.count > limit else { return }
        let leaving = Set(loose.prefix(loose.count - limit).map(\.id))
        let dropped = items.filter { leaving.contains($0.id) }
        items.removeAll { leaving.contains($0.id) }
        dropped.forEach(dispose)
    }

    private func dispose(_ item: Item) {
        guard item.owned, let file = item.file else { return }
        discard(file)
    }

    private func load() {
        guard let data = try? Data(contentsOf: saveURL),
              let saved = try? JSONDecoder.line.decode([Item].self, from: data) else { return }
        items = saved
        forgetMissingFiles()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: saveURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let data = try JSONEncoder.line.encode(items)
            try data.write(to: saveURL, options: .atomic)
        } catch {
            NSLog("Corde: impossible d'enregistrer la corde (\(error.localizedDescription))")
        }
    }
}

private extension JSONEncoder {
    static var line: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

private extension JSONDecoder {
    static var line: JSONDecoder {
        JSONDecoder()
    }
}
