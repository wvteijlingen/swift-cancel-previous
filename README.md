# ExclusiveTask

A Swift macro that runs an `async` method in a managed `Task`, with a selectable
policy for overlapping calls. Cancellation is cooperative, so the method body
should check for cancellation or use cancellation-aware operations. Return
values must be `Sendable`, and captured values must satisfy Swift's concurrency
safety rules.

## Usage

```swift
@ExclusiveTask(.lastWins)
func search(_ query: String) async throws -> [Item] {
    try await Task.sleep(for: .milliseconds(300))
    try Task.checkCancellation()
    return try await api.fetch(query)
}
```

Use `.firstWins` to cancel new invocations while an earlier invocation is still
running. Cancellation is cooperative, so a body that ignores cancellation may
still run to completion and return normally:

```swift
@ExclusiveTask(.firstWins)
func refresh() async throws {
    try await updateCache()
}
```