import ExclusiveTask
import Testing

// MARK: - Tests

struct BehaviorTests {
    @Test
    func `latest call wins`() async throws {
        let helper = Helper()

        let first = Task { try await helper.waitAndAppendLog("a") }
        try await Task.sleep(for: .milliseconds(50))
        let second = Task { try await helper.waitAndAppendLog("b") }

        await #expect(throws: CancellationError.self) {
            _ = try await first.value
        }

        #expect(try await second.value == "b")

        // The body only ran to completion once.
        #expect(await helper.log.entries == ["b"])
    }

    @Test
    func `only last call completes`() async throws {
        let helper = Helper()
        var tasks: [Task<String, Error>] = []
        for query in ["a", "b", "c", "d"] {
            tasks.append(Task { try await helper.waitAndAppendLog(query) })
            try await Task.sleep(for: .milliseconds(30))
        }

        var cancelled = 0
        var completed: [String] = []
        for task in tasks {
            do { completed.append(try await task.value) }
            catch is CancellationError { cancelled += 1 }
        }

        #expect(cancelled == 3)
        #expect(completed == ["d"])
        #expect(await helper.log.entries == ["d"])
    }

    @Test
    func `sequential calls both complete`() async throws {
        let helper = Helper()
        let a = try await helper.waitAndAppendLog("a", delay: 10)
        let b = try await helper.waitAndAppendLog("b", delay: 10)

        #expect([a, b] == ["a", "b"])
        #expect(await helper.log.entries == ["a", "b"])
    }

    @Test
    func `first call wins while running`() async throws {
        let helper = Helper()

        let first = Task { try await helper.waitAndAppendLogFirstWins("first") }
        try await Task.sleep(for: .milliseconds(50))
        let second = Task { try await helper.waitAndAppendLogFirstWins("second") }

        #expect(try await first.value == "first")
        await #expect(throws: CancellationError.self) {
            _ = try await second.value
        }
        #expect(await helper.log.entries == ["first"])

        #expect(try await helper.waitAndAppendLogFirstWins("third", delay: 10) == "third")
        #expect(await helper.log.entries == ["first", "third"])
    }

    @Test
    func `first wins cancellation is cooperative for nonthrowing methods`() async {
        let helper = Helper()

        let first = Task { await helper.waitAndReturnValueFirstWins(1) }
        try? await Task.sleep(for: .milliseconds(50))
        let second = Task { await helper.waitAndReturnValueFirstWins(2) }

        #expect(await first.value == (1, false))
        #expect(await second.value == (2, true))
    }

    @Test
    func `methods in a group cancel each other`() async throws {
        let helper = GroupedHelper()

        let first = Task { try await helper.first() }
        try await Task.sleep(for: .milliseconds(50))
        let second = Task { try await helper.second() }

        await #expect(throws: CancellationError.self) {
            _ = try await first.value
        }
        #expect(try await second.value == "second")
        #expect(await helper.log.entries == ["second"])
    }

    @Test
    func `groups are per instance and incoming behavior applies`() async throws {
        let helper = GroupedHelper()
        let independentHelper = GroupedHelper()

        let first = Task { try await helper.first() }
        try await Task.sleep(for: .milliseconds(50))
        let rejected = Task { try await helper.firstWins() }
        let independent = Task { try await independentHelper.second() }

        #expect(try await first.value == "first")
        await #expect(throws: CancellationError.self) {
            _ = try await rejected.value
        }
        #expect(try await independent.value == "second")
        #expect(await helper.log.entries == ["first"])
        #expect(await independentHelper.log.entries == ["second"])
    }

    @Test
    func `non throwing variant returns values`() async throws {
        let helper = Helper()

        let first = Task { await helper.waitAndReturnValue(1) }
        try await Task.sleep(for: .milliseconds(50))
        let second = Task { await helper.waitAndReturnValue(2) }

        #expect(await first.value == (1, true))
        #expect(await second.value == (2, false))
    }

    @Test
    func `cancelling caller cancels body`() async throws {
        let helper = Helper()

        let task = Task { try await helper.waitForFiveSeconds() }
        try await Task.sleep(for: .milliseconds(100))
        task.cancel()

        await #expect(throws: CancellationError.self) {
            try await task.value
        }

        #expect(await helper.log.entries == ["cancelled"])
    }

    @Test
    func `parameter labels are passed through`() async {
        let helper = Helper()
        let result = await helper.concatenate("src", 3, flag: true)
        #expect(result == "src-3-true")
    }

    @Test
    @MainActor
    func `main actor class`() async throws {
        let model = HelperMainActor()

        let first = Task { try await model.waitAndAppendValue("x") }
        try await Task.sleep(for: .milliseconds(50))
        let second = Task { try await model.waitAndAppendValue("y") }

        _ = try? await first.value
        try await second.value

        #expect(model.applied ==  ["y"])
    }

    @Test
    func `actor`() async throws {
        let model = HelperActor()

        let first = Task { try await model.waitAndAppendValue(1) }
        try await Task.sleep(for: .milliseconds(50))
        let second = Task { try await model.waitAndAppendValue(2) }

        _ = try? await first.value
        try await second.value

        let applied = await model.snapshot()
        #expect(applied == [2])
    }
}
