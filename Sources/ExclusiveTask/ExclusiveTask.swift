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
