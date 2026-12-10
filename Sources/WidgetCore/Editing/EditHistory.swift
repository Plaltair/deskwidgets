import Foundation

/// The earlier states of something being edited, for undo and redo.
public struct EditHistory<State> {
    private var past: [State] = []
    private var future: [State] = []
    private var lastGroup: String?
    private var lastTime = Date.distantPast
    private let limit: Int
    private let pause: TimeInterval

    /// - Parameters:
    ///   - limit: How many steps back are kept.
    ///   - pause: Changes of the same group closer than this are one step.
    public init(limit: Int = 100, pause: TimeInterval = 1) {
        self.limit = limit
        self.pause = pause
    }

    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    /// Notes that something changed.
    /// - Parameters:
    ///   - before: What it was.
    ///   - group: Names a change that comes in many small pieces, such as dragging a slider or typing,
    ///     so one undo takes back all of it. `nil` is always a step of its own.
    public mutating func record(_ before: State, group: String? = nil, at time: Date = Date()) {
        let continues = group != nil && group == lastGroup && time.timeIntervalSince(lastTime) < pause
        lastGroup = group
        lastTime = time
        future = []
        guard !continues else { return }
        past.append(before)
        if past.count > limit { past.removeFirst(past.count - limit) }
    }

    /// - Returns: The state to go back to, or `nil` if there is none.
    public mutating func undo(from current: State) -> State? {
        guard let state = past.popLast() else { return nil }
        future.append(current)
        lastGroup = nil
        return state
    }

    /// - Returns: The state that was last undone, or `nil` if there is none.
    public mutating func redo(from current: State) -> State? {
        guard let state = future.popLast() else { return nil }
        past.append(current)
        lastGroup = nil
        return state
    }
}
