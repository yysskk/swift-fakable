import SwiftDiagnostics
public import SwiftSyntax
import SwiftSyntaxBuilder
public import SwiftSyntaxMacros

/// The implementation of the `@FakeValue` macro.
///
/// It expands to nothing. `@Fakable` reads the attribute off the property when
/// it builds `fake()`, so all this does is report an attribute that would be
/// silently ignored.
public struct FakeValueMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let variable = declaration.as(VariableDeclSyntax.self) else {
            context.diagnose(Diagnostic(removing: node, writtenOn: declaration, message: .misplacedFakeValue))
            return []
        }

        if let type = variable.unreadableFakeValueType {
            context.diagnose(Diagnostic(node: type, message: FakableDiagnostic.unreadableFakeValueType))
            return []
        }

        if !variable.takesFakeParameter || !context.isInsideFakableType {
            context.diagnose(Diagnostic(removing: node, writtenOn: declaration, message: .unusedFakeValue))
        }
        return []
    }
}

extension VariableDeclSyntax {
    /// The value this property's `@FakeValue` stands for, or `nil` when it has
    /// none.
    ///
    /// `@FakeValue(value)` stands for `value` as written. `@FakeValue(of: T.self)`
    /// stands for `T.fake()`, which is written only into the generated method,
    /// so it is checked in the configurations that have one. `nil` as well when
    /// the type is not written as `T.self`, which the peer macro reports.
    var fakeValue: ExprSyntax? {
        guard let argument = fakeValueArgument else {
            return nil
        }
        guard argument.label?.text == "of" else {
            return argument.expression
        }
        return argument.expression.fakeCallOnMetatype
    }

    /// The `of:` argument of this property's `@FakeValue` when it is not
    /// written as `T.self`, or `nil` when there is no such argument.
    ///
    /// The macro reads syntax, so a metatype held in a variable or returned by
    /// a call names no type it could call `fake()` on.
    fileprivate var unreadableFakeValueType: ExprSyntax? {
        guard let argument = fakeValueArgument,
            argument.label?.text == "of",
            argument.expression.fakeCallOnMetatype == nil
        else {
            return nil
        }
        return argument.expression
    }

    /// The argument this property's `@FakeValue` was written with.
    private var fakeValueArgument: LabeledExprSyntax? {
        guard let attribute = attributes.attribute(named: "FakeValue"),
            case .argumentList(let arguments)? = attribute.arguments
        else {
            return nil
        }
        return arguments.first
    }

    /// Whether `fake()` takes a parameter for at least one of the properties
    /// this declaration introduces.
    ///
    /// Mirrors the rules `StructFakeBuilder` applies: a type-level, computed,
    /// or inferred property gets no parameter, and neither does a `let` that
    /// already has a value.
    fileprivate var takesFakeParameter: Bool {
        guard !isStatic else {
            return false
        }
        return bindingsWithResolvedTypes.contains { binding, type in
            type != nil && binding.isStored && !(isConstant && binding.initializer != nil)
        }
    }
}

extension ExprSyntax {
    /// `T.fake()` for an expression written as `T.self`, or `nil` for any
    /// other expression.
    ///
    /// The type keeps its spelling, so `Models.Circle.self` gives
    /// `Models.Circle.fake()` and `Box<Int>.self` gives `Box<Int>.fake()`.
    fileprivate var fakeCallOnMetatype: ExprSyntax? {
        guard let member = self.as(MemberAccessExprSyntax.self),
            member.declName.baseName.tokenKind == .keyword(.self),
            member.declName.argumentNames == nil,
            let base = member.base
        else {
            return nil
        }
        return "\(base.trimmed).fake()"
    }
}
