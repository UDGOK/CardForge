/// Undo and redo over value snapshots. Continuous edits that share a key,
/// such as one slider drag, collapse into a single step.
public struct History<State: Equatable & Sendable>: Sendable {
    public private(set) var current: State
    private var past: [State] = []
    private var future: [State] = []
    private var openKey: String?
    private let limit: Int

    public init(_ state: State, limit: Int = 200) {
        current = state
        self.limit = limit
    }

    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    public mutating func commit(_ state: State, coalescing key: String? = nil) {
        guard state != current else { return }
        if key == nil || key != openKey {
            past.append(current)
            if past.count > limit { past.removeFirst() }
        }
        openKey = key
        current = state
        future = []
    }

    /// Ends a coalesced run, for example when a slider is released.
    public mutating func seal() { openKey = nil }

    public mutating func undo() {
        guard let last = past.popLast() else { return }
        future.append(current)
        current = last
        openKey = nil
    }

    public mutating func redo() {
        guard let next = future.popLast() else { return }
        past.append(current)
        current = next
        openKey = nil
    }
}
