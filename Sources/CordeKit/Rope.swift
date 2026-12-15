import CoreGraphics

public struct Rope: Sendable {
    public var width: CGFloat
    public var top: CGFloat
    public var spacing: CGFloat
    public var margin: CGFloat

    public init(width: CGFloat, top: CGFloat = 10, spacing: CGFloat, margin: CGFloat = 40) {
        self.width = width
        self.top = top
        self.spacing = spacing
        self.margin = margin
    }

    public var sag: CGFloat { min(30, width * 0.018) }

    public func y(at x: CGFloat) -> CGFloat {
        guard width > 0 else { return top }
        let f = min(max(x / width, 0), 1)
        return top + 4 * sag * f * (1 - f)
    }

    public var control: CGPoint {
        CGPoint(x: width / 2, y: top + 2 * sag)
    }

    public func positions(count: Int) -> [CGFloat] {
        guard count > 0 else { return [] }
        let room = max(width - margin * 2, 0)
        let step = count > 1 ? min(spacing, room / CGFloat(count - 1)) : 0
        let start = width / 2 - step * CGFloat(count - 1) / 2
        return (0..<count).map { start + step * CGFloat($0) }
    }
}
