/// Runs one asynchronous read at a time and drops the reply of a cancelled one.
@MainActor
final class SingleFlightRead {
    private var task: Task<Void, Never>?

    /// Starts a read unless one is already running.
    func start<Value: Sendable>(
        priority: TaskPriority? = nil, _ read: @escaping () async -> Value,
        deliver: @escaping (Value) -> Void
    ) {
        guard task == nil else { return }
        task = Task(priority: priority) { [weak self] in
            let value = await read()
            guard !Task.isCancelled, let self else { return }
            self.task = nil
            deliver(value)
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
