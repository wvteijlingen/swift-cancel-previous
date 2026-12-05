import CancelPrevious

/// Thread-safe log used by the test types.
actor Log {
    private(set) var entries: [String] = []
    func append(_ entry: String) { entries.append(entry) }
}


/// Regular, non-isolated class with a throwing, value-returning method.
final class Helper: @unchecked Sendable {
    let log = Log()

    @CancelPrevious
    func waitAndAppendLog(_ query: String, delay: Int = 200) async throws -> String {
        try await Task.sleep(for: .milliseconds(delay))
        try Task.checkCancellation()
        await log.append(query)
        return query
    }

    @CancelPrevious
    func waitForFiveSeconds() async throws {
        do {
            try await Task.sleep(for: .seconds(5))
        } catch {
            await log.append("cancelled")
            throw error
        }
    }

    // Non-throwing variant; the body reports whether it saw cancellation.
    @CancelPrevious
    func waitAndReturnValue(_ value: Int) async -> (value: Int, wasCancelled: Bool) {
        try? await Task.sleep(for: .milliseconds(200))
        return (value, Task.isCancelled)
    }

    // Mixed labeled / unlabeled parameters.
    @CancelPrevious
    func concatenate(_ source: String, _ count: Int, flag: Bool) async -> String {
        "\(source)-\(count)-\(flag)"
    }
}

@MainActor
final class HelperMainActor {
    var applied: [String] = []

    @CancelPrevious
    func waitAndAppendValue(_ value: String) async throws {
        try await Task.sleep(for: .milliseconds(200))
        try Task.checkCancellation()
        applied.append(value)
    }
}

actor HelperActor {
    var applied: [Int] = []

    @CancelPrevious
    func waitAndAppendValue(_ value: Int) async throws {
        try await Task.sleep(for: .milliseconds(200))
        try Task.checkCancellation()
        applied.append(value)
    }

    func snapshot() -> [Int] { applied }
}
