import Foundation
import CordeKit

final class FolderWatcher {
    let folder: URL
    private let screenshotsOnly: Bool
    private let onNew: (URL) -> Void
    private var known: Set<String> = []
    private var source: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?
    private var settling: [URL: Int] = [:]

    init(folder: URL, screenshotsOnly: Bool, onNew: @escaping (URL) -> Void) {
        self.folder = folder
        self.screenshotsOnly = screenshotsOnly
        self.onNew = onNew
    }

    deinit { stop() }

    func start() {
        stop()
        known = Set(names())
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else {
            NSLog("Corde: impossible de surveiller \(folder.path)")
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete],
                                                               queue: .main)
        source.setEventHandler { [weak self] in self?.scheduleScan() }
        source.setCancelHandler { close(fd) }
        source.resume()
        self.source = source
    }

    func stop() {
        pending?.cancel()
        source?.cancel()
        source = nil
    }

    private func scheduleScan() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.scan() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private func names() -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    }

    private func scan() {
        let current = Set(names())
        let fresh = current.subtracting(known)
        known = current
        for name in fresh.sorted() where !name.hasPrefix(".") {
            let url = folder.appendingPathComponent(name)
            guard let kind = MediaType.kind(of: url) else { continue }
            if screenshotsOnly && kind == .video { continue }
            waitUntilWritten(url)
        }
    }

    private func waitUntilWritten(_ url: URL) {
        let size = Self.size(of: url)
        if size > 0, settling[url] == size {
            settling[url] = nil
            if !screenshotsOnly || Self.isScreenCapture(url) { onNew(url) }
            return
        }
        settling[url] = size
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, FileManager.default.fileExists(atPath: url.path) else {
                self?.settling[url] = nil
                return
            }
            self.waitUntilWritten(url)
        }
    }

    private static func size(of url: URL) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
    }

    static func isScreenCapture(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) >= 0
    }
}
