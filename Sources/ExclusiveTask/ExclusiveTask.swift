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
/// Works in regular classes, `@MainActor` classes and actors.
@attached(peer, names: arbitrary)
@attached(body)
public macro ExclusiveTask(_ behavior: ExclusiveTaskBehavior) =
    #externalMacro(
        module: "ExclusiveTaskMacros",
        type: "ExclusiveTaskMacro"
    )

// MARK: - Runtime support used by the macro expansion (not intended for direct use)

public struct _ExclusiveTaskOperation<T>: @unchecked Sendable {
    let body: () async -> T
    public init(_ body: @escaping () async -> T) { self.body = body }
}

public struct _ExclusiveTaskThrowingOperation<T>: @unchecked Sendable {
    let body: () async throws -> T
    public init(_ body: @escaping () async throws -> T) { self.body = body }
}

struct _ExclusiveTaskResult<T>: @unchecked Sendable {
    let value: T
}

/// Holds a handle to the current task. Lock-protected so it is safe in non-isolated classes.
public final class _ExclusiveTaskStorage: @unchecked Sendable {
    private let lock = NSLock()
    private var currentInvocation: (token: InvocationToken, cancel: @Sendable () -> Void)?

    private final class InvocationToken: Sendable {}

    public init() {}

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

    public func run<T>(
        behavior: ExclusiveTaskBehavior,
        _ operation: _ExclusiveTaskOperation<T>
    ) async -> T {
        let task = start(behavior: behavior) { onFinish in
            Task {
                defer { onFinish() }
                return _ExclusiveTaskResult(value: await operation.body())
            }
        }
        return await withTaskCancellationHandler {
            await task.value.value
        } onCancel: {
            task.cancel()
        }
    }

    public func runThrowing<T>(
        behavior: ExclusiveTaskBehavior,
        _ operation: _ExclusiveTaskThrowingOperation<T>
    ) async throws -> T {
        let task = start(behavior: behavior) { onFinish in
            Task {
                defer { onFinish() }
                return _ExclusiveTaskResult(value: try await operation.body())
            }
        }
        return try await withTaskCancellationHandler {
            try await task.value.value
        } onCancel: {
            task.cancel()
        }
    }
}
