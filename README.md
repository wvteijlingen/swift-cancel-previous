# CancelPrevious

A Swift macro that makes an `async` method "latest call wins": each call cancels
the task started by the previous call and runs the original body in a new `Task`.
The call awaits that task and returns (or throws) whatever the body does.

## Usage

```swift
@CancelPrevious
func search(_ query: String) async throws -> [Item] {
    try await Task.sleep(for: .milliseconds(300))
    try Task.checkCancellation()
    return try await api.fetch(query)
}
```