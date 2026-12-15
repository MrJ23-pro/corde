import Foundation

public final class CaptureSettings {
    public typealias Reader = (String) -> Any?
    public typealias Writer = (String, Any?) -> Void

    static let managedKeys = ["location", "show-thumbnail", "target"]
    private static let backupKey = "capture.backup"
    private static let absentKey = "capture.absent"
    private static let enabledKey = "capture.enabled"
    private static let offeredKey = "capture.offered"
    private static let folderKey = "capture.folder"

    public let defaultFolder: URL
    private let defaults: UserDefaults
    private let read: Reader
    private let write: Writer

    public init(defaultFolder: URL, defaults: UserDefaults, read: @escaping Reader, write: @escaping Writer) {
        self.defaultFolder = defaultFolder
        self.defaults = defaults
        self.read = read
        self.write = write
    }

    public static func system(defaults: UserDefaults = .standard) -> CaptureSettings {
        let domain = "com.apple.screencapture" as CFString
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
        return CaptureSettings(
            defaultFolder: pictures.appendingPathComponent("Corde", isDirectory: true),
            defaults: defaults,
            read: { CFPreferencesCopyAppValue($0 as CFString, domain) },
            write: { key, value in
                CFPreferencesSetAppValue(key as CFString, value as CFPropertyList?, domain)
                CFPreferencesAppSynchronize(domain)
            })
    }

    public var isEnabled: Bool { defaults.bool(forKey: Self.enabledKey) }

    public var wasOffered: Bool {
        get { defaults.bool(forKey: Self.offeredKey) }
        set { defaults.set(newValue, forKey: Self.offeredKey) }
    }

    public var chosenFolder: URL? {
        defaults.string(forKey: Self.folderKey).map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    public var folder: URL { chosenFolder ?? defaultFolder }

    public var hasBackup: Bool { defaults.dictionary(forKey: Self.backupKey) != nil }

    public var systemLocation: URL {
        if let path = read("location") as? String, !path.isEmpty {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    public func enable() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if !hasBackup { backUp() }
        write("location", folder.path)
        write("show-thumbnail", false)
        write("target", "file")
        defaults.set(true, forKey: Self.enabledKey)
    }

    public func disable() {
        restore()
        defaults.set(false, forKey: Self.enabledKey)
    }

    public func restore() {
        guard let backup = defaults.dictionary(forKey: Self.backupKey) else { return }
        let absent = Set(defaults.stringArray(forKey: Self.absentKey) ?? [])
        for key in Self.managedKeys {
            if absent.contains(key) {
                write(key, nil)
            } else if let value = backup[key] {
                write(key, value)
            }
        }
        defaults.removeObject(forKey: Self.backupKey)
        defaults.removeObject(forKey: Self.absentKey)
    }

    public func choose(folder url: URL?) throws {
        if let url {
            defaults.set(url.standardizedFileURL.path, forKey: Self.folderKey)
        } else {
            defaults.removeObject(forKey: Self.folderKey)
        }
        if isEnabled { try enable() }
    }

    public func owns(_ url: URL) -> Bool {
        let parent = url.deletingLastPathComponent().standardizedFileURL.path
        return parent == defaultFolder.standardizedFileURL.path
    }

    private func backUp() {
        var saved: [String: Any] = [:]
        var absent: [String] = []
        for key in Self.managedKeys {
            if let value = read(key) {
                saved[key] = value
            } else {
                absent.append(key)
            }
        }
        defaults.set(saved, forKey: Self.backupKey)
        defaults.set(absent, forKey: Self.absentKey)
    }
}
