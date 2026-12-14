import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import XCTest

@testable import ExclusiveTaskMacros

final class MacroExpansionTests: XCTestCase {
    let macros: [String: Macro.Type] = ["ExclusiveTask": ExclusiveTaskMacro.self]

    // NOTE: assertMacroExpansion compares whitespace exactly. If a test fails only on
    // formatting, copy the "actual" output from the failure message into `expandedSource`.

    func testThrowingMethodExpansion() {
        assertMacroExpansion(
            """
            final class Model {
                @ExclusiveTask(.firstWins)
                func search(_ query: String) async throws -> [String] {
                    return []
                }
            }
            """,
            expandedSource: """
            final class Model {
                func search(_ query: String) async throws -> [String] {
                    return try await self._exclusiveTask_search.runThrowing(behavior: .firstWins, _ExclusiveTaskThrowingOperation {
                        try await self._exclusiveTask_search_body(query)
                        })
                }

                private let _exclusiveTask_search = _ExclusiveTaskStorage()

                private func _exclusiveTask_search_body(_ query: String) async throws -> [String]   {
                         return []
                     }
            }
            """,
            macros: macros
        )
    }

    func testNonThrowingMethodExpansion() {
        assertMacroExpansion(
            """
            final class Model {
                @ExclusiveTask(.lastWins)
                func refresh(force: Bool) async {
                    print(force)
                }
            }
            """,
            expandedSource: """
            final class Model {
                func refresh(force: Bool) async {
                    return await self._exclusiveTask_refresh.run(behavior: .lastWins, _ExclusiveTaskOperation {
                        await self._exclusiveTask_refresh_body(force: force)
                        })
                }

                private let _exclusiveTask_refresh = _ExclusiveTaskStorage()

                private func _exclusiveTask_refresh_body(force: Bool) async   {
                         print(force)
                     }
            }
            """,
            macros: macros
        )
    }
}
