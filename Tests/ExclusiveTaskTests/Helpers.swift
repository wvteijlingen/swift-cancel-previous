import ExclusiveTask

/// Thread-safe log used by the test types.
actor Log {
    private(set) var entries: [String] = []
    func append(_ entry: String) { entries.append(entry) }
}


/// Regular, non-isolated class with a throwing, value-returning method.
final class Helper: @unchecked Sendable {
    let log = Log()

    @ExclusiveTask(.lastWins)
    func waitAndAppendLog(_ query: String, delay: Int = 200) async throws -> String {
        try await Task.sleep(for: .milliseconds(delay))
        try Task.checkCancellation()
        await log.append(query)
        return query
    }

    @ExclusiveTask(.lastWins)
    func waitForFiveSeconds() async throws {
        do {
            try await Task.sleep(for: .seconds(5))
        } catch {
            await log.append("cancelled")
            throw error
        }
    }

    // Non-throwing variant; the body reports whether it saw cancellation.
    @ExclusiveTask(.lastWins)
    func waitAndReturnValue(_ value: Int) async -> (value: Int, wasCancelled: Bool) {
        try? await Task.sleep(for: .milliseconds(200))
        return (value, Task.isCancelled)
    }

    @ExclusiveTask(.firstWins)
    func waitAndAppendLogFirstWins(_ query: String, delay: Int = 200) async throws -> String {
        try await Task.sleep(for: .milliseconds(delay))
        try Task.checkCancellation()
        await log.append(query)
        return query
    }

    @ExclusiveTask(.firstWins)
    func waitAndReturnValueFirstWins(_ value: Int) async -> (value: Int, wasCancelled: Bool) {
        try? await Task.sleep(for: .milliseconds(200))
        return (value, Task.isCancelled)
    }

    // Mixed labeled / unlabeled parameters.
    @ExclusiveTask(.lastWins)
    func concatenate(_ source: String, _ count: Int, flag: Bool) async -> String {
        "\(source)-\(count)-\(flag)"
    }
}

@MainActor
final class HelperMainActor {
    var applied: [String] = []

    @ExclusiveTask(.lastWins)
    func waitAndAppendValue(_ value: String) async throws {
        try await Task.sleep(for: .milliseconds(200))
        try Task.checkCancellation()
        applied.append(value)
    }
}

actor HelperActor {
    var applied: [Int] = []

    @ExclusiveTask(.lastWins)
    func waitAndAppendValue(_ value: Int) async throws {
        try await Task.sleep(for: .milliseconds(200))
        try Task.checkCancellation()
        applied.append(value)
    }

    func snapshot() -> [Int] { applied }
}

final class GroupedHelper: @unchecked Sendable {
    let log = Log()

    private func perform(_ value: String) async throws -> String {
        try await Task.sleep(for: .milliseconds(200))
        try Task.checkCancellation()
        await log.append(value)
        return value
    }

    @ExclusiveTask(.lastWins, group: "shared")
    func first() async throws -> String { try await perform("first") }

    @ExclusiveTask(.lastWins, group: "shared")
    func second() async throws -> String { try await perform("second") }

    @ExclusiveTask(.firstWins, group: "shared")
    func firstWins() async throws -> String { try await perform("firstWins") }
}
