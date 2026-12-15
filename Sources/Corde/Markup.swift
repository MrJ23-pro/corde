import AppKit
import AVKit
import UniformTypeIdentifiers

final class Markup: NSObject, NSSharingServiceDelegate {
    static let shared = Markup()

    var onSaved: (URL) -> Void = { _ in }

    private var target: URL?
    private lazy var anchor: NSWindow = {
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        window.collectionBehavior = [.transient, .ignoresCycle, .canJoinAllSpaces]
        return window
    }()

    func edit(_ url: URL) {
        guard let service = NSSharingService(named: NSSharingService.Name("com.apple.MarkupUI.Markup")),
              service.canPerform(withItems: [url]) else {
            NSWorkspace.shared.open(url)
            return
        }
        target = url
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            anchor.setFrame(area.insetBy(dx: area.width * 0.15, dy: area.height * 0.12), display: false)
        }
        anchor.orderFront(nil)
        service.delegate = self
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: [url])
    }

    func sharingService(_ sharingService: NSSharingService,
                        sourceWindowForShareItems items: [Any],
                        sharingContentScope: UnsafeMutablePointer<NSSharingService.SharingContentScope>) -> NSWindow? {
        anchor
    }

    func sharingService(_ sharingService: NSSharingService, sourceFrameOnScreenForShareItem item: Any) -> NSRect {
        anchor.frame
    }

    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        DispatchQueue.main.async {
            self.anchor.orderOut(nil)
            self.save(items.first)
        }
    }

    func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        DispatchQueue.main.async {
            self.anchor.orderOut(nil)
            self.target = nil
        }
    }

    private func save(_ result: Any?) {
        guard let target, let result else { return }
        self.target = nil
        switch result {
        case let url as URL:
            write(try? Data(contentsOf: url), to: target)
        case let image as NSImage:
            write(Self.encode(image, like: target), to: target)
        case let provider as NSItemProvider:
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                DispatchQueue.main.async {
                    guard let data, let image = NSImage(data: data) else { return }
                    self.write(Self.encode(image, like: target), to: target)
                }
            }
        default:
            break
        }
    }

    private func write(_ data: Data?, to target: URL) {
        guard let data, !data.isEmpty else { return }
        do {
            try data.write(to: target, options: .atomic)
            onSaved(target)
        } catch {
            NSLog("Corde: \(error.localizedDescription)")
        }
    }

    private static func encode(_ image: NSImage, like target: URL) -> Data? {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        switch target.pathExtension.lowercased() {
        case "jpg", "jpeg": return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.92])
        case "tif", "tiff": return tiff
        default: return rep.representation(using: .png, properties: [:])
        }
    }
}

@MainActor
final class Trimmer: NSObject, NSWindowDelegate {
    static let shared = Trimmer()

    var onSaved: (URL) -> Void = { _ in }

    private var window: NSWindow?

    func edit(_ url: URL) {
        window?.close()
        let player = AVPlayer(url: url)
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .inline

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 480),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.title = tr("Découper « %@ »", url.deletingPathExtension().lastPathComponent)
        window.contentView = view
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.delegate = self
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)

        Task { @MainActor in
            for _ in 0..<50 where !view.canBeginTrimming {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            guard view.canBeginTrimming else { return }
            let result = await view.beginTrimming()
            if result == .okButton, let item = player.currentItem {
                export(item, to: url)
            }
            window.close()
        }
    }

    func windowWillClose(_ notification: Notification) {
        (window?.contentView as? AVPlayerView)?.player?.pause()
        window = nil
    }

    private func export(_ item: AVPlayerItem, to target: URL) {
        let start = item.reversePlaybackEndTime.isValid ? item.reversePlaybackEndTime : .zero
        let end = item.forwardPlaybackEndTime.isValid ? item.forwardPlaybackEndTime : item.duration
        guard let session = AVAssetExportSession(asset: item.asset, presetName: AVAssetExportPresetPassthrough) else { return }
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(target.pathExtension)
        session.outputURL = temp
        session.outputFileType = target.pathExtension.lowercased() == "mp4" ? .mp4 : .mov
        session.timeRange = CMTimeRange(start: start, end: end)
        Task { @MainActor [weak self] in
            await session.export()
            guard session.status == .completed else {
                NSLog("Corde: découpage impossible (\(session.error?.localizedDescription ?? ""))")
                return
            }
            do {
                _ = try FileManager.default.replaceItemAt(target, withItemAt: temp)
                self?.onSaved(target)
            } catch {
                NSLog("Corde: \(error.localizedDescription)")
            }
        }
    }
}

@MainActor
final class Zoom {
    private let panel: NSPanel
    private let imageView = NSImageView()
    private(set) var showing: URL?

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .transient]
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.wantsLayer = true
        imageView.layer?.cornerRadius = 14
        imageView.layer?.masksToBounds = true
        panel.contentView = imageView
    }

    func show(_ url: URL, video: Bool, on screen: NSScreen) {
        guard showing != url else { return }
        let image: NSImage?
        if video {
            image = Thumbnails.cached(url)
        } else {
            image = NSImage(contentsOf: url)
        }
        guard let image, image.size.width > 0, image.size.height > 0 else { return }
        showing = url
        let area = screen.visibleFrame
        let scale = min(area.width * 0.6 / image.size.width, area.height * 0.55 / image.size.height, 2)
        let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        let origin = NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2 - area.height * 0.08)
        imageView.image = image
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        guard showing != nil else { return }
        showing = nil
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.12
            panel.animator().alphaValue = 0
        }, completionHandler: { [panel] in
            MainActor.assumeIsolated {
                if panel.alphaValue == 0 { panel.orderOut(nil) }
            }
        })
    }
}
