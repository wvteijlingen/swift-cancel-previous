import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import XCTest

@testable import CancelPreviousMacros

final class MacroExpansionTests: XCTestCase {
    let macros: [String: Macro.Type] = ["CancelPrevious": CancelPreviousMacro.self]

    // NOTE: assertMacroExpansion compares whitespace exactly. If a test fails only on
    // formatting, copy the "actual" output from the failure message into `expandedSource`.

    func testThrowingMethodExpansion() {
        assertMacroExpansion(
            """
            final class Model {
                @CancelPrevious
                func search(_ query: String) async throws -> [String] {
                    return []
                }
            }
            """,
            expandedSource: """
            final class Model {
                func search(_ query: String) async throws -> [String] {
                    return try await self._cancelPrevious_search.runThrowing(_CancelPreviousThrowingOperation {
                        try await self._cancelPrevious_search_body(query)
                        })
                }

                private let _cancelPrevious_search = _CancelPreviousStorage()

                private func _cancelPrevious_search_body(_ query: String) async throws -> [String]   {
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
                @CancelPrevious
                func refresh(force: Bool) async {
                    print(force)
                }
            }
            """,
            expandedSource: """
            final class Model {
                func refresh(force: Bool) async {
                    return await self._cancelPrevious_refresh.run(_CancelPreviousOperation {
                        await self._cancelPrevious_refresh_body(force: force)
                        })
                }

                private let _cancelPrevious_refresh = _CancelPreviousStorage()

                private func _cancelPrevious_refresh_body(force: Bool) async   {
                         print(force)
                     }
            }
            """,
            macros: macros
        )
    }
}
