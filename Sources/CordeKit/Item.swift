import Foundation

public enum ItemKind: String, Codable, Sendable {
    case image, video, text, link
}

public struct Item: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var kind: ItemKind
    public var file: URL?
    public var text: String?
    public var added: Date
    public var pinned: Bool
    public var owned: Bool
    public var recognized: String?
    public var revision = 0

    private enum CodingKeys: String, CodingKey {
        case id, kind, file, text, added, pinned, owned, recognized
    }

    public init(id: UUID = UUID(), kind: ItemKind, file: URL? = nil, text: String? = nil,
                added: Date = Date(), pinned: Bool = false, owned: Bool = false, recognized: String? = nil) {
        self.id = id
        self.kind = kind
        self.file = file
        self.text = text
        self.added = added
        self.pinned = pinned
        self.owned = owned
        self.recognized = recognized
    }

    public static func image(_ url: URL, owned: Bool) -> Item {
        Item(kind: .image, file: url, owned: owned)
    }

    public static func video(_ url: URL, owned: Bool) -> Item {
        Item(kind: .video, file: url, owned: owned)
    }

    public static func note(_ text: String) -> Item {
        Item(kind: .text, text: text)
    }

    public static func link(_ url: URL) -> Item {
        Item(kind: .link, text: url.absoluteString)
    }

    public var isFile: Bool { kind == .image || kind == .video }

    public var linkURL: URL? {
        guard kind == .link, let text else { return nil }
        return URL(string: text)
    }

    public var searchableText: String {
        [text, recognized, file?.deletingPathExtension().lastPathComponent]
            .compactMap { $0 }
            .joined(separator: "\n")
    }

    public func matches(_ query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let haystack = searchableText
        return words.allSatisfy {
            haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}

public enum MediaType {
    public static let images: Set<String> = ["png", "jpg", "jpeg", "heic", "tif", "tiff", "gif", "bmp", "webp"]
    public static let videos: Set<String> = ["mov", "mp4", "m4v"]

    public static func kind(of url: URL) -> ItemKind? {
        let ext = url.pathExtension.lowercased()
        if images.contains(ext) { return .image }
        if videos.contains(ext) { return .video }
        return nil
    }
}

public enum Clip {
    public enum Content: Equatable {
        case text(String)
        case link(URL)
    }

    public static func classify(_ raw: String) -> Content? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if !trimmed.contains(where: \.isWhitespace),
           let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           ["http", "https"].contains(scheme),
           let host = url.host, host.contains(".") {
            return .link(url)
        }
        return .text(raw)
    }
}
