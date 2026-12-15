import AppKit
import CordeKit

enum CardSize: String, CaseIterable {
    case small, medium, large

    var scale: CGFloat {
        switch self {
        case .small: 0.8
        case .medium: 1
        case .large: 1.35
        }
    }

    var title: String {
        switch self {
        case .small: tr("Petite")
        case .medium: tr("Moyenne")
        case .large: tr("Grande")
        }
    }
}

struct Metrics {
    let scale: CGFloat

    var cardWidth: CGFloat { (150 * scale).rounded() }
    var photoMaxHeight: CGFloat { (104 * scale).rounded() }
    var spacing: CGFloat { cardWidth + 24 }
    var panelHeight: CGFloat { photoMaxHeight + 104 }
}

@MainActor
final class LineState: ObservableObject {
    @Published var revealed = false
    @Published var query = ""
    @Published var hovered: UUID?
    @Published var copied: UUID?
    @Published var selected: Set<UUID> = []
    @Published var swing = 0
    @Published var size: CardSize {
        didSet { UserDefaults.standard.set(size.rawValue, forKey: "size") }
    }

    @Published var theme: Theme {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "theme") }
    }

    var metrics: Metrics { Metrics(scale: size.scale) }

    init() {
        size = CardSize(rawValue: UserDefaults.standard.string(forKey: "size") ?? "") ?? .medium
        theme = Theme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .classic
    }

    func flashCopied(_ id: UUID) {
        copied = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            if self?.copied == id { self?.copied = nil }
        }
    }
}

@MainActor
protocol ItemActions: AnyObject {
    func click(_ item: Item)
    func shiftClick(_ item: Item)
    func open(_ item: Item)
    func edit(_ item: Item)
    func remove(_ item: Item)
    func menu(for item: Item, in view: NSView) -> NSMenu
    func dragGroup(for item: Item) -> [Item]
    func dragImage(for item: Item) -> NSImage
    func dragBegan()
    func dragEnded(_ items: [Item], operation: NSDragOperation)
}

final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, key: String = "", checked: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
        state = checked ? .on : .off
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func run() {
        handler()
    }
}
