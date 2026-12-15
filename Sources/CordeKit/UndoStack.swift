import Foundation

public final class UndoStack {
    public struct Step {
        public let name: String
        let undo: () -> Void
    }

    private var steps: [Step] = []
    private let limit: Int

    public init(limit: Int = 30) {
        self.limit = limit
    }

    public var nextName: String? { steps.last?.name }
    public var isEmpty: Bool { steps.isEmpty }

    public func push(_ name: String, undo: @escaping () -> Void) {
        steps.append(Step(name: name, undo: undo))
        if steps.count > limit { steps.removeFirst(steps.count - limit) }
    }

    @discardableResult
    public func undo() -> String? {
        guard let step = steps.popLast() else { return nil }
        step.undo()
        return step.name
    }

    public func clear() {
        steps.removeAll()
    }
}
