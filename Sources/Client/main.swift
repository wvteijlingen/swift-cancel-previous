import ExclusiveTask

// A regular class. (@unchecked Sendable only because the async method below is
// called from a different isolation domain in this demo; that is a Swift 6
// rule about async methods on non-Sendable classes, unrelated to the macro.)
final class SearchModel: @unchecked Sendable {
    var results: [String] = []

    @ExclusiveTask(.lastWins)
    func search(_ query: String, limit: Int = 2) async throws -> [String] {
        print("start  \(query)")
        try await Task.sleep(for: .milliseconds(300))   // throws CancellationError if superseded
        try Task.checkCancellation()

        let found = (1...limit).map { "\(query) result \($0)" }
        results = found
        print("done   \(query)")
        return found
    }
}

// Also works with @MainActor classes, and with non-throwing methods.
@MainActor
final class MainActorModel {
    var last = ""

    @ExclusiveTask(.lastWins)
    func update(to value: String) async -> String {
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return "cancelled \(value)" }
        last = value
        return "applied \(value)"
    }
}

let model = SearchModel()
var calls: [(String, Task<[String], Error>)] = []
for (query, limit) in [("a", 2), ("ab", 2), ("abc", 3)] {
    calls.append((query, Task { try await model.search(query, limit: limit) }))
    try? await Task.sleep(for: .milliseconds(50))
}
for (query, task) in calls {
    do { print("\(query) ->", try await task.value) }
    catch { print("\(query) -> error:", error) }
}

let mainModel = MainActorModel()
let x = Task { await mainModel.update(to: "x") }
try? await Task.sleep(for: .milliseconds(50))
let y = Task { await mainModel.update(to: "y") }
print(await x.value, "|", await y.value, "| last:", mainModel.last)
