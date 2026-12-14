import Foundation

/// Controls how an `ExclusiveTask` method handles overlapping calls.
public enum ExclusiveTaskBehavior: Sendable, Equatable {
    /// Cancels the previous invocation and starts the new one.
    case lastWins
    /// Cancels the new invocation when another invocation is still running.
    ///
    /// The new invocation's body still needs to cooperate with cancellation.
    case firstWins
}

/// Makes an `async` method exclusive according to the selected behavior.
///
/// The body runs in a fresh `Task`; the call awaits that task and returns (or throws)
/// whatever the body does. Cancellation is cooperative: the body should check
/// `Task.isCancelled`, call `try Task.checkCancellation()`, or use cancellable
/// operations such as `Task.sleep`. With `.firstWins`, a body that ignores
/// cancellation may still run to completion and return normally.
///
/// The method must be `async`; it may also `throws` and return a value.
/// Its return value must be `Sendable`, and captured values must satisfy Swift's
/// concurrency-safety rules.
/// Works in regular classes, `@MainActor` classes and actors.
@attached(peer, names: arbitrary)
@attached(body)
public macro ExclusiveTask(_ behavior: ExclusiveTaskBehavior) =
    #externalMacro(
        module: "ExclusiveTaskMacros",
        type: "ExclusiveTaskMacro"
    )

/// Methods with the same group name share cancellation state within each instance.
@attached(peer, names: arbitrary)
@attached(body)
public macro ExclusiveTask(_ behavior: ExclusiveTaskBehavior, group: String) =
    #externalMacro(
        module: "ExclusiveTaskMacros",
        type: "ExclusiveTaskMacro"
    )

// MARK: - Runtime support used by the macro expansion (not intended for direct use)

/// Holds a handle to the current task. Lock-protected so it is safe in non-isolated classes.
public final class _ExclusiveTaskStorage: @unchecked Sendable {
    private let lock = NSLock()
    private var currentInvocation: (token: InvocationToken, cancel: @Sendable () -> Void)?

    private final class InvocationToken: Sendable {}

    public init() {}

    public static func group<Owner: AnyObject & Sendable>(
        for owner: Owner,
        named name: String
    ) async -> _ExclusiveTaskStorage {
        await ExclusiveTaskGroupRegistry.shared.storage(for: owner, named: name)
    }

    deinit { currentInvocation?.cancel() }

    private func start<S: Sendable, F: Error>(
        behavior: ExclusiveTaskBehavior,
        make: (_ onFinish: @escaping @Sendable () -> Void) -> Task<S, F>
    ) -> Task<S, F> {
        lock.lock()

        if behavior == .firstWins, currentInvocation != nil {
            let task = make({})
            lock.unlock()
            task.cancel()
            return task
        }

        if behavior == .lastWins {
            currentInvocation?.cancel()
            currentInvocation = nil
        }

        let token = InvocationToken()
        let task = make { [weak self] in self?.finish(token) }
        currentInvocation = (token, { task.cancel() })
        lock.unlock()
        return task
    }

    private func finish(_ token: InvocationToken) {
        lock.lock()
        defer { lock.unlock() }
        if currentInvocation?.token === token {
            currentInvocation = nil
        }
    }

    public func run<T: Sendable>(
        behavior: ExclusiveTaskBehavior,
        _ operation: @escaping @Sendable () async -> T
    ) async -> T {
        let task = start(behavior: behavior) { onFinish in
            Task {
                defer { onFinish() }
                return await operation()
            }
        }

        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    public func runThrowing<T: Sendable>(
        behavior: ExclusiveTaskBehavior,
        _ operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        let task = start(behavior: behavior) { onFinish in
            Task {
                defer { onFinish() }
                return try await operation()
            }
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }
}

private actor ExclusiveTaskGroupRegistry {
    private struct Key: Hashable {
        let owner: ObjectIdentifier
        let name: String
    }

    private final class Entry {
        weak var owner: AnyObject?
        weak var storage: _ExclusiveTaskStorage?

        init(owner: AnyObject, storage: _ExclusiveTaskStorage) {
            self.owner = owner
            self.storage = storage
        }
    }

    static let shared = ExclusiveTaskGroupRegistry()
    private var entries: [Key: Entry] = [:]

    func storage(for owner: AnyObject, named name: String) -> _ExclusiveTaskStorage {
        entries = entries.filter { $0.value.owner != nil && $0.value.storage != nil }

        let key = Key(owner: ObjectIdentifier(owner), name: name)
        if let entry = entries[key],
            entry.owner === owner,
            let storage = entry.storage
        {
            return storage
        }

        let storage = _ExclusiveTaskStorage()
        entries[key] = Entry(owner: owner, storage: storage)
        return storage
    }
}
