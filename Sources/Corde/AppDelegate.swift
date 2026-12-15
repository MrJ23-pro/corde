import AppKit
import Carbon
import Combine
import CordeKit
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, ItemActions {
    private let support: URL = {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Corde", isDirectory: true)
    }()
    private var clipsFolder: URL { support.appendingPathComponent("Copies", isDirectory: true) }

    private let capture = CaptureSettings.system()
    private let state = LineState()
    private let undo = UndoStack()
    private let zoom = Zoom()
    private let search = SearchPanel()
    private let prefs = UserDefaults.standard

    private var line: Line!
    private var controller: LineController!
    private var statusItem: NSStatusItem!
    private var watcher: FolderWatcher?
    private var clipboard: ClipboardWatcher!
    private var shortcutsWindow: ShortcutsWindow?
    private var globalKeys: [HotKeys.Token] = []
    private var lineKeys: [HotKeys.Token] = []
    private var zoomTask: DispatchWorkItem?
    private var watchers: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        prefs.register(defaults: [
            "clip.images": true,
            "clip.text": false,
            "clip.links": false,
            "reveal.hover": true,
            "peek": true,
            "zoom": false
        ])

        line = Line(saveURL: support.appendingPathComponent("corde.json"), limit: 15) { url in
            Thumbnails.forget(url)
            try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
        }
        controller = LineController(line: line, state: state, actions: self)
        controller.hoverEnabled = prefs.bool(forKey: "reveal.hover")
        controller.onPointerOverLine = { [weak self] over in self?.setLineKeys(over) }
        controller.onHide = { [weak self] in
            self?.zoomTask?.cancel()
            self?.zoom.hide()
        }

        clipboard = ClipboardWatcher { [weak self] found in
            MainActor.assumeIsolated { self?.hang(found) }
        }
        applyClipboardPrefs()

        if capture.isEnabled {
            do { try capture.enable() } catch { NSLog("Corde: \(error.localizedDescription)") }
        }
        watchCaptures()
        setUpStatusItem()
        setUpSearch()
        registerGlobalKeys()

        Markup.shared.onSaved = { [weak self] url in self?.fileChanged(url) }
        Trimmer.shared.onSaved = { [weak self] url in self?.fileChanged(url) }

        state.$hovered
            .removeDuplicates()
            .sink { [weak self] id in self?.hoverChanged(id) }
            .store(in: &watchers)

        NSApp.servicesProvider = self
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.controller.resize() }
        }

        for item in line.items where item.kind == .image && item.recognized == nil {
            readText(of: item)
        }

        if !capture.wasOffered {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                MainActor.assumeIsolated { self?.offerCaptures() }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if capture.isEnabled { capture.restore() }
    }

    // MARK: Hanging

    private func watchCaptures() {
        watcher?.stop()
        let folder = capture.isEnabled ? capture.folder : capture.systemLocation
        let watcher = FolderWatcher(folder: folder, screenshotsOnly: !capture.isEnabled) { [weak self] url in
            MainActor.assumeIsolated { self?.hangFile(url, peek: true) }
        }
        watcher.start()
        self.watcher = watcher
    }

    private func hangFile(_ url: URL, pinned: Bool = false, peek: Bool) {
        guard let kind = MediaType.kind(of: url) else { return }
        var item = kind == .video ? Item.video(url, owned: capture.owns(url)) : Item.image(url, owned: capture.owns(url))
        item.pinned = pinned
        guard let added = line.add(item) else { return }
        if added.kind == .image { readText(of: added) }
        if peek && prefs.bool(forKey: "peek") { controller.peek() }
    }

    private func hang(_ found: ClipboardWatcher.Found) {
        switch found {
        case .text(let text):
            line.add(.note(text))
        case .link(let url):
            line.add(.link(url))
        case .image(let png):
            do {
                try FileManager.default.createDirectory(at: clipsFolder, withIntermediateDirectories: true)
                let url = clipsFolder.appendingPathComponent(tr("Copie %@", Self.stamp.string(from: Date())) + ".png")
                try png.write(to: url)
                if let added = line.add(.image(url, owned: true)) { readText(of: added) }
            } catch {
                NSLog("Corde: \(error.localizedDescription)")
            }
        }
        state.swing += 1
    }

    private static let stamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss.SSS"
        return formatter
    }()

    private func readText(of item: Item) {
        guard let file = item.file else { return }
        let id = item.id
        TextReader.read(file) { [weak self] text in
            MainActor.assumeIsolated { self?.line.setRecognized(id, text: text) }
        }
    }

    private func fileChanged(_ url: URL) {
        Thumbnails.forget(url)
        guard let item = line.items.first(where: { $0.file?.standardizedFileURL == url.standardizedFileURL }) else { return }
        line.touch(item.id)
        if let updated = line.item(item.id), updated.kind == .image { readText(of: updated) }
    }

    @objc func hangOnLine(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = pboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        for url in urls {
            if MediaType.kind(of: url) != nil {
                hangFile(url, pinned: true, peek: false)
            } else if let text = try? String(contentsOf: url, encoding: .utf8), !text.isEmpty, text.count < 200_000 {
                if let added = line.add(.note(text)), !added.pinned { line.setPinned(added.id, true) }
            }
        }
        controller.show(sticky: true)
    }

    // MARK: Selection

    private var selection: [Item] {
        line.hanging.filter { state.selected.contains($0.id) }
    }

    private func group(for item: Item) -> [Item] {
        state.selected.contains(item.id) ? selection : [item]
    }

    func shiftClick(_ item: Item) {
        if state.selected.contains(item.id) {
            state.selected.remove(item.id)
        } else {
            state.selected.insert(item.id)
        }
    }

    func click(_ item: Item) {
        if !state.selected.isEmpty {
            state.selected = []
            return
        }
        copy([item])
    }

    // MARK: Item actions

    private func copy(_ items: [Item]) {
        guard !items.isEmpty else { return }
        var entries: [NSPasteboardItem] = []
        if items.allSatisfy({ !$0.isFile }) {
            let entry = NSPasteboardItem()
            let joined = items.compactMap(\.text).joined(separator: "\n\n")
            entry.setString(joined, forType: .string)
            if items.count == 1, items[0].kind == .link { entry.setString(joined, forType: .URL) }
            entries.append(entry)
        } else {
            for item in items {
                let entry = NSPasteboardItem()
                switch item.kind {
                case .image:
                    guard let file = item.file, let image = NSImage(contentsOf: file) else { continue }
                    if file.pathExtension.lowercased() == "png", let data = try? Data(contentsOf: file) {
                        entry.setData(data, forType: .png)
                    }
                    if let tiff = image.tiffRepresentation { entry.setData(tiff, forType: .tiff) }
                case .video:
                    guard let file = item.file else { continue }
                    entry.setString(file.absoluteString, forType: .fileURL)
                case .text, .link:
                    entry.setString(item.text ?? "", forType: .string)
                }
                entries.append(entry)
            }
        }
        entries.forEach { $0.setData(Data(), forType: .corde) }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(entries)
        clipboard.ignoreCurrent()
        items.forEach { state.flashCopied($0.id) }
    }

    func open(_ item: Item) {
        switch item.kind {
        case .image, .video:
            if let file = item.file { NSWorkspace.shared.open(file) }
        case .link:
            if let url = item.linkURL { NSWorkspace.shared.open(url) }
        case .text:
            edit(item)
        }
    }

    func edit(_ item: Item) {
        switch item.kind {
        case .image:
            if let file = item.file {
                controller.hide()
                Markup.shared.edit(file)
            }
        case .video:
            if let file = item.file {
                controller.hide()
                Trimmer.shared.edit(file)
            }
        case .text, .link:
            controller.hide()
            let id = item.id
            HeldWindow.hold(item) { [weak self] text in
                MainActor.assumeIsolated { self?.line.replaceText(id, with: text) }
            }
        }
    }

    private func quickLook(_ item: Item) {
        if let file = item.file {
            QuickLook.shared.show(file)
        } else if let url = temporaryFile(for: item) {
            QuickLook.shared.show(url)
        }
    }

    func remove(_ item: Item) {
        letGo([item])
    }

    private func letGo(_ items: [Item]) {
        guard !items.isEmpty else { return }
        var trashed: [(Item, URL?)] = []
        for item in items {
            guard let removed = line.remove(item.id, keepFile: true) else { continue }
            var inTrash: URL?
            if removed.owned, let file = removed.file {
                Thumbnails.forget(file)
                var result: NSURL?
                try? FileManager.default.trashItem(at: file, resultingItemURL: &result)
                inTrash = result as URL?
            }
            trashed.append((removed, inTrash))
            state.selected.remove(item.id)
        }
        guard !trashed.isEmpty else { return }
        undo.push(trashed.count > 1 ? tr("Décrocher %d éléments", trashed.count) : tr("Décrocher")) { [weak self] in
            for (item, inTrash) in trashed {
                if let inTrash, let file = item.file {
                    try? FileManager.default.moveItem(at: inTrash, to: file)
                }
                self?.line.restore(item)
            }
        }
    }

    private func setPinned(_ items: [Item], _ pinned: Bool) {
        let changed = items.filter { $0.pinned != pinned }
        guard !changed.isEmpty else { return }
        changed.forEach { line.setPinned($0.id, pinned) }
        undo.push(pinned ? tr("Épingler") : tr("Détacher")) { [weak self] in
            changed.forEach { self?.line.setPinned($0.id, !pinned) }
        }
    }

    func dragGroup(for item: Item) -> [Item] {
        group(for: item)
    }

    func dragImage(for item: Item) -> NSImage {
        let card = CardView(item: item, metrics: state.metrics, style: state.theme.style,
                            image: item.file.flatMap(Thumbnails.cached))
        let renderer = ImageRenderer(content: card)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        return renderer.nsImage ?? NSImage(size: NSSize(width: 40, height: 40))
    }

    func dragBegan() {
        controller.dragging = true
        zoom.hide()
    }

    func dragEnded(_ items: [Item], operation: NSDragOperation) {
        controller.dragging = false
        if operation.contains(.delete) {
            letGo(items)
            return
        }
        for item in items {
            if let file = item.file, !FileManager.default.fileExists(atPath: file.path) {
                Thumbnails.forget(file)
                line.remove(item.id, keepFile: true)
                state.selected.remove(item.id)
            }
        }
    }

    func menu(for item: Item, in view: NSView) -> NSMenu {
        let menu = NSMenu()
        let items = group(for: item)
        if items.count > 1 {
            menu.addItem(ActionItem(tr("Copier %d éléments", items.count)) { [weak self] in self?.copy(items) })
            menu.addItem(.separator())
            menu.addItem(ActionItem(tr("Partager…")) { [weak self, weak view] in
                guard let view else { return }
                self?.share(items, from: view)
            })
            menu.addItem(ActionItem(tr("Enregistrer sur le Bureau")) { [weak self] in self?.saveToDesktop(items) })
            menu.addItem(.separator())
            let allPinned = items.allSatisfy(\.pinned)
            menu.addItem(ActionItem(allPinned ? tr("Détacher") : tr("Épingler")) { [weak self] in
                self?.setPinned(items, !allPinned)
            })
            menu.addItem(ActionItem(tr("Décrocher %d éléments", items.count)) { [weak self] in self?.letGo(items) })
            menu.addItem(ActionItem(tr("Tout désélectionner")) { [weak self] in self?.state.selected = [] })
            return menu
        }

        menu.addItem(ActionItem(tr("Copier")) { [weak self] in self?.copy([item]) })
        menu.addItem(ActionItem(item.kind == .link ? tr("Ouvrir dans le navigateur") : tr("Ouvrir")) { [weak self] in
            self?.open(item)
        })
        switch item.kind {
        case .image: menu.addItem(ActionItem(tr("Annoter")) { [weak self] in self?.edit(item) })
        case .video: menu.addItem(ActionItem(tr("Découper")) { [weak self] in self?.edit(item) })
        case .text: menu.addItem(ActionItem(tr("Modifier")) { [weak self] in self?.edit(item) })
        case .link: break
        }
        menu.addItem(ActionItem(tr("Coup d’œil")) { [weak self] in self?.quickLook(item) })
        if item.kind != .video {
            menu.addItem(ActionItem(tr("Garder devant moi")) { HeldWindow.hold(item) })
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem(tr("Partager…")) { [weak self, weak view] in
            guard let view else { return }
            self?.share([item], from: view)
        })
        menu.addItem(ActionItem(tr("Enregistrer sur le Bureau")) { [weak self] in self?.saveToDesktop([item]) })
        if let file = item.file {
            menu.addItem(ActionItem(tr("Afficher dans le Finder")) {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            })
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem(item.pinned ? tr("Détacher") : tr("Épingler")) { [weak self] in
            self?.setPinned([item], !item.pinned)
        })
        menu.addItem(ActionItem(tr("Décrocher")) { [weak self] in self?.letGo([item]) })
        return menu
    }

    private func share(_ items: [Item], from view: NSView) {
        let content: [Any] = items.compactMap { item in
            switch item.kind {
            case .image, .video: item.file
            case .link: item.linkURL
            case .text: item.text
            }
        }
        NSSharingServicePicker(items: content).show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }

    private func saveToDesktop(_ items: [Item]) {
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
        var created: [URL] = []
        for item in items {
            do {
                if let file = item.file {
                    let target = Self.freeName(file.lastPathComponent, in: desktop)
                    try FileManager.default.copyItem(at: file, to: target)
                    created.append(target)
                } else {
                    let name = item.kind == .link ? tr("Lien") + ".txt" : tr("Note") + ".txt"
                    let target = Self.freeName(name, in: desktop)
                    try (item.text ?? "").write(to: target, atomically: true, encoding: .utf8)
                    created.append(target)
                }
            } catch {
                NSSound.beep()
                NSLog("Corde: \(error.localizedDescription)")
            }
        }
        guard !created.isEmpty else { return }
        undo.push(tr("Enregistrer sur le Bureau")) {
            created.forEach { try? FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
        }
    }

    private static func freeName(_ name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var target = folder.appendingPathComponent(name)
        var n = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = folder.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
            n += 1
        }
        return target
    }

    private func temporaryFile(for item: Item) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Corde \(item.id.uuidString.prefix(6)).txt")
        do {
            try (item.text ?? "").write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    private func undoLast() {
        if undo.undo() == nil { NSSound.beep() }
    }

    // MARK: Zoom

    private func hoverChanged(_ id: UUID?) {
        zoomTask?.cancel()
        guard let id, prefs.bool(forKey: "zoom"), state.revealed,
              let item = line.item(id), item.isFile, let file = item.file else {
            zoom.hide()
            return
        }
        let task = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.state.hovered == id, self.state.revealed, !self.controller.dragging,
                      let screen = self.controller.panel.screen else { return }
                self.zoom.show(file, video: item.kind == .video, on: screen)
            }
        }
        zoomTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + (zoom.showing == nil ? 0.45 : 0.05), execute: task)
    }

    // MARK: Keys

    private var toggleShortcut: Shortcut { Shortcut.load("shortcut.toggle", default: .toggleLine) }
    private var searchShortcut: Shortcut { Shortcut.load("shortcut.search", default: .search) }

    private func registerGlobalKeys() {
        globalKeys.forEach { HotKeys.shared.unregister($0) }
        globalKeys = [
            HotKeys.shared.register(toggleShortcut) { [weak self] in
                MainActor.assumeIsolated { self?.controller.toggle() }
            },
            HotKeys.shared.register(searchShortcut) { [weak self] in
                MainActor.assumeIsolated { self?.openSearch() }
            }
        ].compactMap { $0 }
    }

    private func setLineKeys(_ on: Bool) {
        lineKeys.forEach { HotKeys.shared.unregister($0) }
        lineKeys = []
        guard on else { return }
        let keys: [(Shortcut, () -> Void)] = [
            (Shortcut(keyCode: kVK_ANSI_Z, modifiers: Shortcut.command), { [weak self] in self?.undoLast() }),
            (Shortcut(keyCode: kVK_ANSI_C, modifiers: Shortcut.command), { [weak self] in
                guard let self else { return }
                self.copy(self.selection.isEmpty ? self.hoveredItems : self.selection)
            }),
            (Shortcut(keyCode: kVK_Delete, modifiers: 0), { [weak self] in
                guard let self else { return }
                self.letGo(self.selection.isEmpty ? self.hoveredItems : self.selection)
            }),
            (Shortcut(keyCode: kVK_Space, modifiers: 0), { [weak self] in
                guard let self, let item = self.hoveredItems.first else { return }
                self.zoom.hide()
                self.quickLook(item)
            }),
            (Shortcut(keyCode: kVK_Escape, modifiers: 0), { [weak self] in
                guard let self else { return }
                if self.state.selected.isEmpty { self.controller.hide() } else { self.state.selected = [] }
            })
        ]
        lineKeys = keys.compactMap { shortcut, action in
            HotKeys.shared.register(shortcut) { MainActor.assumeIsolated { action() } }
        }
    }

    private var hoveredItems: [Item] {
        state.hovered.flatMap { line.item($0) }.map { [$0] } ?? []
    }

    private func showShortcuts() {
        if shortcutsWindow == nil {
            let window = ShortcutsWindow(toggle: toggleShortcut, search: searchShortcut)
            window.toggleField.onChange = { [weak self] shortcut in
                shortcut.save("shortcut.toggle")
                self?.registerGlobalKeys()
            }
            window.searchField.onChange = { [weak self] shortcut in
                shortcut.save("shortcut.search")
                self?.registerGlobalKeys()
            }
            let suspend: (Bool) -> Void = { [weak self] recording in
                guard let self else { return }
                if recording {
                    self.globalKeys.forEach { HotKeys.shared.unregister($0) }
                    self.globalKeys = []
                } else {
                    self.registerGlobalKeys()
                }
            }
            window.toggleField.onRecording = suspend
            window.searchField.onRecording = suspend
            shortcutsWindow = window
        }
        shortcutsWindow?.present()
    }

    // MARK: Search

    private func setUpSearch() {
        search.onChange = { [weak self] query in
            MainActor.assumeIsolated { self?.state.query = query }
        }
        search.onSubmit = { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let newest = self.line.matching(self.state.query).max(by: { $0.added < $1.added }) {
                    self.copy([newest])
                }
                self.search.close(notify: true)
            }
        }
        search.onClose = { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.state.query = ""
                self.controller.searching = false
                self.controller.hide()
            }
        }
    }

    private func openSearch() {
        if search.isOpen {
            search.close(notify: true)
            return
        }
        state.query = ""
        controller.searching = true
        controller.show(sticky: true)
        search.open(below: controller.panel.frame)
    }

    // MARK: Captures

    private func offerCaptures() {
        capture.wasOffered = true
        let alert = NSAlert()
        alert.messageText = tr("Corde peut s’occuper de vos captures d’écran")
        alert.informativeText = tr("Elles iront dans Images › Corde au lieu du Bureau, sans la vignette flottante, et s’accrocheront tout de suite à la corde. Seules celles que vous sortez de la corde sont gardées.\n\nVos réglages actuels sont mis de côté et remis en place quand Corde quitte.")
        alert.addButton(withTitle: tr("Oui, s’en occuper"))
        alert.addButton(withTitle: tr("Pas maintenant"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            setCapturesManaged(true)
        }
    }

    private func setCapturesManaged(_ on: Bool) {
        do {
            if on { try capture.enable() } else { capture.disable() }
        } catch {
            showError(tr("Impossible de prendre en charge les captures"), error)
        }
        watchCaptures()
    }

    private func chooseCaptureFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = tr("Choisir")
        panel.message = tr("Où ranger les nouvelles captures d’écran ?")
        panel.directoryURL = capture.folder
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try capture.choose(folder: url)
        } catch {
            showError(tr("Impossible d’utiliser ce dossier"), error)
        }
        watchCaptures()
    }

    private func showError(_ title: String, _ error: Error) {
        let alert = NSAlert(error: error)
        alert.messageText = title
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    // MARK: Menu bar

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = StatusIcon.make(filled: clipboard.isActive)
        statusItem.button?.toolTip = "Corde"
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let toggle = ActionItem(controller.isShown ? tr("Ranger la corde") : tr("Afficher la corde"),
                                key: toggleShortcut.keyEquivalent) { [weak self] in
            self?.controller.toggle()
        }
        toggle.keyEquivalentModifierMask = toggleShortcut.eventModifiers
        menu.addItem(toggle)
        let find = ActionItem(tr("Rechercher…"), key: searchShortcut.keyEquivalent) { [weak self] in self?.openSearch() }
        find.keyEquivalentModifierMask = searchShortcut.eventModifiers
        menu.addItem(find)
        let undoItem = ActionItem(undo.nextName.map { tr("Annuler : %@", $0) } ?? tr("Annuler")) { [weak self] in
            self?.undoLast()
        }
        undoItem.isEnabled = !undo.isEmpty
        menu.addItem(undoItem)
        menu.addItem(.separator())

        menu.addItem(ActionItem(tr("S’occuper de mes captures d’écran"), checked: capture.isEnabled) { [weak self] in
            guard let self else { return }
            self.setCapturesManaged(!self.capture.isEnabled)
        })
        menu.addItem(ActionItem(tr("Dossier des captures…")) { [weak self] in self?.chooseCaptureFolder() })
        menu.addItem(ActionItem(tr("Ouvrir le dossier des captures")) { [weak self] in
            guard let self else { return }
            NSWorkspace.shared.open(self.capture.isEnabled ? self.capture.folder : self.capture.systemLocation)
        })
        menu.addItem(.separator())

        menu.addItem(submenu(tr("Accrocher ce que je copie"), [
            clipToggle(tr("Texte"), key: "clip.text"),
            clipToggle(tr("Liens"), key: "clip.links"),
            clipToggle(tr("Images"), key: "clip.images")
        ]))
        menu.addItem(submenu(tr("Thème"), Theme.allCases.map { theme in
            ActionItem(theme.title, checked: state.theme == theme) { [weak self] in self?.state.theme = theme }
        }))
        menu.addItem(submenu(tr("Taille"), CardSize.allCases.map { size in
            ActionItem(size.title, checked: state.size == size) { [weak self] in
                self?.state.size = size
                self?.controller.resize()
            }
        }))
        menu.addItem(submenu(tr("Réglages"), [
            prefToggle(tr("Descendre au survol de la barre des menus"), key: "reveal.hover") { [weak self] on in
                self?.controller.hoverEnabled = on
            },
            prefToggle(tr("Montrer chaque nouvelle capture"), key: "peek"),
            prefToggle(tr("Agrandir au survol"), key: "zoom") { [weak self] on in
                if !on { self?.zoom.hide() }
            },
            ActionItem(tr("Ouvrir au démarrage"), checked: SMAppService.mainApp.status == .enabled) {
                do {
                    if SMAppService.mainApp.status == .enabled {
                        try SMAppService.mainApp.unregister()
                    } else {
                        try SMAppService.mainApp.register()
                    }
                } catch {
                    NSSound.beep()
                    NSLog("Corde: \(error.localizedDescription)")
                }
            },
            .separator(),
            ActionItem(tr("Raccourcis…")) { [weak self] in self?.showShortcuts() }
        ]))
        menu.addItem(submenu(tr("Langue"), languageItems()))
        menu.addItem(.separator())

        let clear = ActionItem(tr("Tout décrocher")) { [weak self] in
            guard let self else { return }
            self.letGo(self.line.items.filter { !$0.pinned })
        }
        clear.isEnabled = line.items.contains { !$0.pinned }
        menu.addItem(clear)
        menu.addItem(ActionItem(tr("Quitter Corde"), key: "q") { NSApp.terminate(nil) })
    }

    private static let languages: [(code: String?, name: String)] = [
        (nil, ""), ("fr", "Français"), ("en", "English"), ("es", "Español"),
        ("de", "Deutsch"), ("it", "Italiano"), ("pt-BR", "Português (Brasil)")
    ]

    private func languageItems() -> [NSMenuItem] {
        let chosen = (prefs.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String])?.first
        return Self.languages.map { language in
            ActionItem(language.code == nil ? tr("Comme le système") : language.name,
                       checked: chosen == language.code) { [weak self] in
                self?.switchLanguage(to: language.code)
            }
        }
    }

    private func switchLanguage(to code: String?) {
        if let code {
            prefs.set([code], forKey: "AppleLanguages")
        } else {
            prefs.removeObject(forKey: "AppleLanguages")
        }
        prefs.synchronize()
        let path = Bundle.main.bundlePath
        let relaunch = Process()
        relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
        relaunch.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", path]
        try? relaunch.run()
        NSApp.terminate(nil)
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let menu = NSMenu()
        items.forEach(menu.addItem)
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    private func prefToggle(_ title: String, key: String, then: ((Bool) -> Void)? = nil) -> NSMenuItem {
        ActionItem(title, checked: prefs.bool(forKey: key)) { [weak self] in
            guard let self else { return }
            let on = !self.prefs.bool(forKey: key)
            self.prefs.set(on, forKey: key)
            then?(on)
        }
    }

    private func clipToggle(_ title: String, key: String) -> NSMenuItem {
        prefToggle(title, key: key) { [weak self] _ in self?.applyClipboardPrefs() }
    }

    private func applyClipboardPrefs() {
        clipboard.acceptsText = prefs.bool(forKey: "clip.text")
        clipboard.acceptsLinks = prefs.bool(forKey: "clip.links")
        clipboard.acceptsImages = prefs.bool(forKey: "clip.images")
        clipboard.isActive ? clipboard.start() : clipboard.stop()
        statusItem?.button?.image = StatusIcon.make(filled: clipboard.isActive)
    }
}

enum StatusIcon {
    static func make(filled: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 16), flipped: true) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()
            let rope = NSBezierPath()
            rope.move(to: NSPoint(x: 1, y: 3))
            rope.curve(to: NSPoint(x: 19, y: 3), controlPoint1: NSPoint(x: 7, y: 6.5), controlPoint2: NSPoint(x: 13, y: 6.5))
            rope.lineWidth = 1.3
            rope.lineCapStyle = .round
            rope.stroke()

            let left = NSBezierPath(roundedRect: NSRect(x: 3.5, y: 6, width: 5.5, height: 8), xRadius: 1.2, yRadius: 1.2)
            let right = NSBezierPath(roundedRect: NSRect(x: 11, y: 6, width: 5.5, height: 7), xRadius: 1.2, yRadius: 1.2)
            left.lineWidth = 1.2
            right.lineWidth = 1.2
            left.stroke()
            if filled { right.fill() } else { right.stroke() }
            return true
        }
        image.isTemplate = true
        return image
    }
}
