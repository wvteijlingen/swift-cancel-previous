import Foundation

/// Holds a handle to the current task. Lock-protected so it is safe in non-isolated classes.
public final class _ExclusiveTaskStorage: @unchecked Sendable {
  private let lock = NSLock()
  private var currentInvocation: (token: InvocationToken, cancel: @Sendable () -> Void)?

  private final class InvocationToken: Sendable {}

  public init() {}

  public static func group<Owner: AnyObject>(
    for owner: Owner,
    named name: String
  ) async -> _ExclusiveTaskStorage {
    await ExclusiveTaskGroupRegistry.shared.storage(for: ObjectIdentifier(owner), named: name)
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
