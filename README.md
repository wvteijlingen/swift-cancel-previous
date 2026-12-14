# ExclusiveTask

A Swift macro that ensures methods only run "one at a time". This is useful for multiple scenarios, such as
deduplicating network calls, ensuring that stale search queries are cancelled, etc.

Cancellation is cooperative, so the method body should check for cancellation or use cancellation-aware operations.
Methods that ignore cancellation may still run to completion.

## Usage

**Use `.lastWins` to cancel previous invocations**

In this example, a second invocation of `search()` will cause the first invocation to be cancelled.

```swift
@ExclusiveTask(.lastWins)
func search(_ query: String) async throws {
    let items = try await api.searchForItems(query)
    try Task.checkCancellation()
    self.items = items
}
```

**Use `.firstWins` to cancel new invocations while an earlier invocation is still running**

In this example, a second invocation of `refresh()` will be cancelled immediately if the first invocation is still
running.

```swift
@ExclusiveTask(.firstWins)
func refresh() async throws {
    let items = try await api.fetchAllItems()
    try Task.checkCancellation()
    self.items = items
}
```

### Shared cancellation groups

Methods can share cancellation state by using the same group name.  Both these methods will cancel their own and each
others' previous invocation:

```swift
@ExclusiveTask(.lastWins, group: "dataLoading")
func search(_ query: String) async throws {
    let items = try await api.searchForItems(query)
    try Task.checkCancellation()
    self.items = items
}

@ExclusiveTask(.lastWins, group: "dataLoading")
func refresh() async throws {
    let items = try await api.fetchAllItems()
    try Task.checkCancellation()
    self.items = items
}
```