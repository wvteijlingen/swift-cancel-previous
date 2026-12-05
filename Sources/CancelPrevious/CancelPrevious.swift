import Foundation

/// Makes an `async` method "latest call wins".
///
/// Each call cancels the task started by the previous call and runs the original
/// body in a fresh `Task`. The call itself awaits that task and returns (or throws)
/// whatever the body does. The body is responsible for checking cancellation
/// (`Task.isCancelled`, `try Task.checkCancellation()`, or cancellable awaits like
/// `Task.sleep`).
///
/// The method must be `async`; it may also `throws` and return a value.
/// Works in regular classes, `@MainActor` classes and actors.
@attached(peer, names: arbitrary)
@attached(body)
public macro CancelPrevious() = #externalMacro(
    module: "CancelPreviousMacros",
    type: "CancelPreviousMacro"
)

// MARK: - Runtime support used by the macro expansion (not intended for direct use)

public struct _CancelPreviousOperation<T>: @unchecked Sendable {
    let body: () async -> T
    public init(_ body: @escaping () async -> T) { self.body = body }
}

public struct _CancelPreviousThrowingOperation<T>: @unchecked Sendable {
    let body: () async throws -> T
    public init(_ body: @escaping () async throws -> T) { self.body = body }
}

struct _CancelPreviousResult<T>: @unchecked Sendable {
    let value: T
}

/// Holds a handle to the current task. Lock-protected so it is safe in non-isolated classes.
public final class _CancelPreviousStorage: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelCurrent: (@Sendable () -> Void)?

    public init() {}

    deinit { cancelCurrent?() }

    /// Cancels the previous task and starts a new one atomically.
    private func start<S: Sendable, F: Error>(_ make: () -> Task<S, F>) -> Task<S, F> {
        lock.lock()
        defer { lock.unlock() }
        cancelCurrent?()
        let task = make()
        cancelCurrent = { task.cancel() }
        return task
    }

    public func run<T>(_ operation: _CancelPreviousOperation<T>) async -> T {
        let task = start {
            Task { _CancelPreviousResult(value: await operation.body()) }
        }
        return await withTaskCancellationHandler {
            await task.value.value
        } onCancel: {
            task.cancel()
        }
    }

    public func runThrowing<T>(_ operation: _CancelPreviousThrowingOperation<T>) async throws -> T {
        let task = start {
            Task { _CancelPreviousResult(value: try await operation.body()) }
        }
        return try await withTaskCancellationHandler {
            try await task.value.value
        } onCancel: {
            task.cancel()
        }
    }
}
