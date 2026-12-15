import Foundation

public struct Shortcut: Codable, Equatable, Sendable {
    public static let command = 0x0100
    public static let shift = 0x0200
    public static let option = 0x0800
    public static let control = 0x1000

    public var keyCode: Int
    public var modifiers: Int

    public init(keyCode: Int, modifiers: Int) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public static let toggleLine = Shortcut(keyCode: 0x11, modifiers: control | option)
    public static let search = Shortcut(keyCode: 0x03, modifiers: control | option)

    public var isUsable: Bool {
        modifiers & (Self.command | Self.option | Self.control) != 0
    }

    public var modifierSymbols: String {
        var symbols = ""
        if modifiers & Self.control != 0 { symbols += "⌃" }
        if modifiers & Self.option != 0 { symbols += "⌥" }
        if modifiers & Self.shift != 0 { symbols += "⇧" }
        if modifiers & Self.command != 0 { symbols += "⌘" }
        return symbols
    }

    public static func load(_ key: String, default fallback: Shortcut, from defaults: UserDefaults = .standard) -> Shortcut {
        guard let data = defaults.data(forKey: key),
              let shortcut = try? JSONDecoder().decode(Shortcut.self, from: data) else { return fallback }
        return shortcut
    }

    public func save(_ key: String, to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: key) }
    }
}
