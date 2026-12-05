# CancelPrevious

A Swift macro that makes an `async` method "latest call wins": each call cancels
the task started by the previous call and runs the original body in a new `Task`.
The call awaits that task and returns (or throws) whatever the body does.

Requires Swift 6.0+ (body macros) and swift-syntax 600+.

## Try it

    swift run Client

Expected: "a" and "ab" fail with CancellationError, "abc" returns its results.

## Tests

    swift test

`BehaviorTests` runs the macro for real (latest call wins, caller cancellation,
non-throwing and throwing variants, regular class, @MainActor class, actor).
`MacroExpansionTests` checks the generated source; those compare whitespace
exactly, so adjust `expandedSource` if only formatting differs.

## Usage

    @CancelPrevious
    func search(_ query: String) async throws -> [Item] {
        try await Task.sleep(for: .milliseconds(300))   // debounce
        try Task.checkCancellation()
        return try await api.fetch(query)
    }

Rules:
- The method must be `async`. It may `throws` (plain `throws` only) and return a value.
- It must live in a class or actor (it stores a task holder). No static methods,
  no inout or variadic parameters. Overloads with the same base name collide on
  the generated storage property.
- Works in regular classes, `@MainActor` classes and actors.
- A superseded call receives whatever its (cancelled) body returns or throws, e.g.
  CancellationError. If the caller's own task is cancelled, the body task is cancelled too.
- The body must check for cancellation itself.
- Under Swift 6 rules, calling a nonisolated async method on a non-Sendable class
  from another isolation domain is rejected by the compiler regardless of this macro.

## How it expands

    private let _cancelPrevious_search = _CancelPreviousStorage()
    private func _cancelPrevious_search_body(_ query: String) async throws -> [Item] { /* original body */ }

    func search(_ query: String) async throws -> [Item] {
        return try await self._cancelPrevious_search.runThrowing(_CancelPreviousThrowingOperation {
            try await self._cancelPrevious_search_body(query)
        })
    }

`self` and the arguments are captured strongly until the task finishes.
