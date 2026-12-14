import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxMacros

enum ExclusiveTaskError: Error, CustomStringConvertible {
    case notAFunction
    case isStatic
    case notAsync
    case unsupportedThrows
    case noBody
    case missingBehavior

    var description: String {
        switch self {
        case .notAFunction:      "@ExclusiveTask can only be applied to methods"
        case .isStatic:          "@ExclusiveTask does not support static methods"
        case .notAsync:          "@ExclusiveTask methods must be 'async' because each call awaits its task"
        case .unsupportedThrows: "@ExclusiveTask does not support 'rethrows' or typed throws; use plain 'throws'"
        case .noBody:            "@ExclusiveTask requires a method body"
        case .missingBehavior:   "@ExclusiveTask requires a behavior argument"
        }
    }
}

public struct ExclusiveTaskMacro: PeerMacro, BodyMacro {

    private static func validated(_ declaration: some DeclSyntaxProtocol) throws -> FunctionDeclSyntax {
        guard let fn = declaration.as(FunctionDeclSyntax.self) else {
            throw ExclusiveTaskError.notAFunction
        }
        if fn.modifiers.contains(where: { $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class) }) {
            throw ExclusiveTaskError.isStatic
        }
        guard let effects = fn.signature.effectSpecifiers, effects.asyncSpecifier != nil else {
            throw ExclusiveTaskError.notAsync
        }
        if let throwsClause = effects.throwsClause,
           throwsClause.throwsSpecifier.tokenKind == .keyword(.rethrows) || throwsClause.type != nil {
            throw ExclusiveTaskError.unsupportedThrows
        }
        return fn
    }

    private static func storageName(for fn: FunctionDeclSyntax) -> String {
        "_exclusiveTask_\(fn.name.text)"
    }

    private static func bodyName(for fn: FunctionDeclSyntax) -> String {
        "_exclusiveTask_\(fn.name.text)_body"
    }

    private static func behaviorArgument(from node: AttributeSyntax) throws -> String {
        guard case .argumentList(let arguments)? = node.arguments,
              let argument = arguments.first else {
            throw ExclusiveTaskError.missingBehavior
        }
        return argument.expression.trimmedDescription
    }

    private static func groupArgument(from node: AttributeSyntax) -> String? {
        guard case .argumentList(let arguments)? = node.arguments else { return nil }
        return arguments.first { $0.label?.text == "group" }?
            .expression.trimmedDescription
    }

    // Generates:
    //   private let _exclusiveTask_<name> = _ExclusiveTaskStorage()
    //   private func _exclusiveTask_<name>_body(<same signature>) { <original body> }
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let fn = try validated(declaration)
        guard let body = fn.body else { throw ExclusiveTaskError.noBody }

        // Keep the method's own attributes (e.g. @MainActor), minus this macro.
        let keptAttributes = AttributeListSyntax(fn.attributes.filter { element in
            if case .attribute(let attr) = element,
               attr.attributeName.trimmedDescription == "ExclusiveTask" {
                return false
            }
            return true
        })
        let isNonisolated = fn.modifiers.contains { $0.name.tokenKind == .keyword(.nonisolated) }
        let nonisolatedKeyword = isNonisolated ? "nonisolated " : ""

        // The signature (parameters, async/throws, return type) is copied unchanged.
        let bodyFunc: DeclSyntax = """
            \(keptAttributes)
            private \(raw: nonisolatedKeyword)func \(raw: bodyName(for: fn))\(fn.genericParameterClause)\(fn.signature) \(fn.genericWhereClause) \(body)
            """

        guard groupArgument(from: node) == nil else { return [bodyFunc] }
        let storage: DeclSyntax =
            "private let \(raw: storageName(for: fn)) = _ExclusiveTaskStorage()"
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
        guard fn.body != nil else { throw ExclusiveTaskError.noBody }
        let behavior = try behaviorArgument(from: node)

        let isThrowing = fn.signature.effectSpecifiers?.throwsClause != nil

        let args = fn.signature.parameterClause.parameters.map { p -> String in
            let label = p.firstName.trimmedDescription
            let local = (p.secondName ?? p.firstName).trimmedDescription
            return label == "_" ? local : "\(label): \(local)"
        }.joined(separator: ", ")

        let storage = groupArgument(from: node).map {
            "_ExclusiveTaskStorage.group(for: self, named: \($0))"
        } ?? "self.\(storageName(for: fn))"
        let call = "self.\(bodyName(for: fn))(\(args))"

        if isThrowing {
            return [
                """
                return try await \(raw: storage).runThrowing(behavior: \(raw: behavior)) {
                    try await \(raw: call)
                }
                """
            ]
        } else {
            return [
                """
                return await \(raw: storage).run(behavior: \(raw: behavior)) {
                    await \(raw: call)
                }
                """
            ]
        }
    }
}

@main
struct ExclusiveTaskPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [ExclusiveTaskMacro.self]
}
