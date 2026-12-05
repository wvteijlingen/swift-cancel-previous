import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxMacros

enum CancelPreviousError: Error, CustomStringConvertible {
    case notAFunction
    case isStatic
    case notAsync
    case unsupportedThrows
    case noBody

    var description: String {
        switch self {
        case .notAFunction:      "@CancelPrevious can only be applied to methods"
        case .isStatic:          "@CancelPrevious does not support static methods"
        case .notAsync:          "@CancelPrevious methods must be 'async' because each call awaits its task"
        case .unsupportedThrows: "@CancelPrevious does not support 'rethrows' or typed throws; use plain 'throws'"
        case .noBody:            "@CancelPrevious requires a method body"
        }
    }
}

public struct CancelPreviousMacro: PeerMacro, BodyMacro {

    private static func validated(_ declaration: some DeclSyntaxProtocol) throws -> FunctionDeclSyntax {
        guard let fn = declaration.as(FunctionDeclSyntax.self) else {
            throw CancelPreviousError.notAFunction
        }
        if fn.modifiers.contains(where: { $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class) }) {
            throw CancelPreviousError.isStatic
        }
        guard let effects = fn.signature.effectSpecifiers, effects.asyncSpecifier != nil else {
            throw CancelPreviousError.notAsync
        }
        if let throwsClause = effects.throwsClause,
           throwsClause.throwsSpecifier.tokenKind == .keyword(.rethrows) || throwsClause.type != nil {
            throw CancelPreviousError.unsupportedThrows
        }
        return fn
    }

    private static func storageName(for fn: FunctionDeclSyntax) -> String {
        "_cancelPrevious_\(fn.name.text)"
    }

    private static func bodyName(for fn: FunctionDeclSyntax) -> String {
        "_cancelPrevious_\(fn.name.text)_body"
    }

    // Generates:
    //   private let _cancelPrevious_<name> = _CancelPreviousStorage()
    //   private func _cancelPrevious_<name>_body(<same signature>) { <original body> }
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let fn = try validated(declaration)
        guard let body = fn.body else { throw CancelPreviousError.noBody }

        // Keep the method's own attributes (e.g. @MainActor), minus this macro.
        let keptAttributes = AttributeListSyntax(fn.attributes.filter { element in
            if case .attribute(let attr) = element,
               attr.attributeName.trimmedDescription == "CancelPrevious" {
                return false
            }
            return true
        })
        let isNonisolated = fn.modifiers.contains { $0.name.tokenKind == .keyword(.nonisolated) }
        let nonisolatedKeyword = isNonisolated ? "nonisolated " : ""

        let storage: DeclSyntax =
            "private let \(raw: storageName(for: fn)) = _CancelPreviousStorage()"

        // The signature (parameters, async/throws, return type) is copied unchanged.
        let bodyFunc: DeclSyntax = """
            \(keptAttributes)
            private \(raw: nonisolatedKeyword)func \(raw: bodyName(for: fn))\(fn.genericParameterClause)\(fn.signature) \(fn.genericWhereClause) \(body)
            """

        return [storage, bodyFunc]
    }

    // Replaces the method body: cancel the previous task, run the generated body method
    // in a new task, and await its result.
    public static func expansion(
        of node: AttributeSyntax,
        providingBodyFor declaration: some DeclSyntaxProtocol & WithOptionalCodeBlockSyntax,
        in context: some MacroExpansionContext
    ) throws -> [CodeBlockItemSyntax] {
        let fn = try validated(declaration)
        guard fn.body != nil else { throw CancelPreviousError.noBody }

        let isThrowing = fn.signature.effectSpecifiers?.throwsClause != nil

        let args = fn.signature.parameterClause.parameters.map { p -> String in
            let label = p.firstName.trimmedDescription
            let local = (p.secondName ?? p.firstName).trimmedDescription
            return label == "_" ? local : "\(label): \(local)"
        }.joined(separator: ", ")

        let storage = storageName(for: fn)
        let call = "self.\(bodyName(for: fn))(\(args))"

        if isThrowing {
            return [
                """
                return try await self.\(raw: storage).runThrowing(_CancelPreviousThrowingOperation {
                    try await \(raw: call)
                })
                """
            ]
        } else {
            return [
                """
                return await self.\(raw: storage).run(_CancelPreviousOperation {
                    await \(raw: call)
                })
                """
            ]
        }
    }
}

@main
struct CancelPreviousPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [CancelPreviousMacro.self]
}
