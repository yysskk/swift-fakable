# Advanced Usage

The rules `@Fakable` follows when it generates `fake()`.

## Overview

``Fakable(condition:)`` is an attached member macro. It never sees types — only the syntax
of the declaration it is attached to. Every rule below follows from that:
decisions come from the text you wrote, not from what the compiler later
resolves it to.

## Which struct properties become parameters

`fake()` takes exactly the parameters the memberwise initializer takes, because
its body calls that initializer. A property is included when it is an identifier
binding with an **explicit type annotation** that is stored, is not `static`,
and is not a `let` that already has a value:

```swift
@Fakable
struct Profile {
    let id: String             // included
    var nickname: String?      // included
    var visits: Int {          // included: an observer leaves it stored
        didSet { log(visits) }
    }
    let x, y: Int              // included: a parameter each
    static let version = 1     // skipped: type-level
    let createdAt = Date()     // skipped: no type annotation, and a let with a value
    var displayName: String {  // skipped: computed
        nickname ?? id
    }
}
```

The type-annotation requirement is the one that surprises people: the macro has
no type information, so an inferred property gives it nothing to write a
parameter type from. Annotate it to include it.

A `var` that declares its own value defaults to that value, as the memberwise
initializer does: `var page: Int = 1` gives `page: Int = 1`, and
`var note: String? = "draft"` gives `"draft"` rather than `nil`. A
`public fake()` is the exception. Its default arguments may reference only
public declarations, which the macro cannot check, so it takes a declared value
only when that value is a literal and uses the type's default otherwise.

A property inside `#if` is a parameter only where that clause holds, as it is
for the memberwise initializer. Each clause gets a `fake()` of its own, and a
block without `#else` gains one for the configuration where no clause holds. A
block that declares no stored properties does not split `fake()`. Blocks in
sequence multiply — two that declare properties give four variants — so keep
conditional properties in as few blocks as you can.

Parameters keep declaration order, and the body forwards them to the memberwise
initializer by label. Because it calls `Self(...)`, `fake()` needs the
memberwise initializer, which Swift synthesizes only for a struct with no `init`
in its body — declare any custom `init` in an extension so the memberwise one
survives. An `init` in the body that takes exactly the stored properties as
labels, in order, and is neither failable, `throws`, nor `async` stands in for
it; any other is an error reported on that `init`.

A struct with no stored properties generates nothing, which is not an error.

## Which enum case `fake()` returns

1. The case marked ``FakeCase()``, if there is one.
2. Otherwise the first case **without** associated values, wherever it appears
   — it needs no values invented for it.
3. Otherwise the first case whose values can all be written, with each
   associated value defaulted.
4. An enum with no cases generates nothing, and the macro warns.

```swift
@Fakable
enum UserRole {
    case user(id: String)
    case guest                          // fake() == .guest
    case admin(id: String, level: Int)
}

@Fakable
enum Account {
    case user(id: String)               // fake() == .user(id: "")
    case admin(id: String, level: Int)
}
```

A marked case's values are filled in the same way, and one the macro cannot
write is an error on the marker. Mark at most one case, on a declaration of its
own.

The chosen case's associated values are the parameters `fake()` takes, each
defaulted by its type, so `fake()` with no arguments returns what it always did
and a test can name just the value it cares about:

```swift
@Fakable
enum Connection {
    case connected(host: String, port: Int)
}

Connection.fake()                      // .connected(host: "", port: 0)
Connection.fake(host: "example.com")   // .connected(host: "example.com", port: 0)
```

A label the case declares is the parameter's argument label; a value declared
without one is positional, so `case tapped(String, at: Int)` gives
`fake(_ value0: String = "", at: Int = 0)`. A case that names such a value
itself keeps that name: `case tapped(_ title: String)` gives
`fake(_ title: String = "")`.

## Default values

| Type as written | Default |
| --- | --- |
| `String`, `Substring` | `""` |
| `Character` | `" "` |
| `Int`, `Int8`, `Int16`, `Int32`, `Int64`, `Int128` | `0` |
| `UInt`, `UInt8`, `UInt16`, `UInt32`, `UInt64`, `UInt128` | `0` |
| `Double`, `Float`, `Float16`, `CGFloat`, `TimeInterval` | `0.0` |
| `Bool` | `false` |
| `Decimal` | `0` |
| `Date` | `Date(timeIntervalSince1970: 0)` |
| `UUID` | `UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))` |
| `URL` | `URL(fileURLWithPath: "/")` |
| `Data` | `Data()` |
| `Duration` | `.zero` |
| `CGPoint`, `CGSize`, `CGRect`, `CGVector` | the zero value, as `CGPoint()` and so on |
| `T?`, `T!`, or `Optional<T>` | `nil` |
| `[K: V]` or `Dictionary<K, V>` | `[:]` |
| `[T]`, `Array<T>`, `ArraySlice<T>`, or `ContiguousArray<T>` | `[]` |
| `Set<T>` | `[]` |
| a generic parameter of the enclosing type | none — the parameter is required |
| a closure, tuple, `any P`, `P & Q`, or metatype | none — the parameter is required |
| any other named type | `.fake()` |

- **Optional wins first.** `String?` is `nil`, not `""`.
- **Sugar and longhand are the same type**, since which collection a type is
  comes from the syntax node rather than from the text: `[String]` and
  `Array<String>` are both `[]`, `[String: Int]` and `Dictionary<String, Int>`
  both `[:]`, and `String?`, `String!`, and `Optional<String>` all `nil`.
- **A module qualifier is dropped**, so `Swift.String` and `Foundation.Date`
  take the defaults `String` and `Date` take. Only `Swift`, `Foundation`, and
  `CoreGraphics` count as qualifiers; `Models.Date` keeps the `.fake()` fallback.
- **A geometry type gets its zero value from an initializer**: `CGPoint()`
  rather than `.zero`, since Foundation names `CGPoint`, `CGSize`, `CGRect`,
  and `CGVector` while `.zero` is declared in CoreGraphics.
- **A Foundation value type gets a deterministic value**: `Date` is the epoch
  and `UUID` is the nil UUID, so two fakes of the same model are equal.
- **Only a named type falls back to `.fake()`.** A closure, tuple, `any P`,
  `P & Q`, or metatype is a required parameter instead, and a closure
  parameter is marked `@escaping`. Give a protocol-typed property a default
  with ``FakeValue(of:)``.
- **Matching is on the written spelling.** `typealias UserID = String` resolves
  to `.fake()`, not `""`. Write the underlying type, make the alias target
  `@Fakable`, or pass the value explicitly.

The `.fake()` fallback is what makes nested models compose. If a nested type has
no `fake()`, the failure surfaces as `value of type 'X' has no member 'fake'` in
the generated code — add ``Fakable(condition:)`` to that type, or pass the parameter
explicitly.

For a type you cannot attach the macro to — one from another module, a class, or
an actor — conform it to ``FakeProvider`` instead. The protocol is the `.fake()`
contract written down: one `static func fake() -> Self`, checked by the compiler
and usable from generic code.

```swift
extension CLLocationCoordinate2D: FakeProvider {
    public static func fake() -> Self {
        Self(latitude: 0, longitude: 0)
    }
}
```

## Overriding a default

``FakeValue(_:)`` on a stored property sets the default its parameter takes,
ahead of a declared value and of the type's default. It is the only way to give
a `let` a default of your own:

```swift
@Fakable
struct User {
    @FakeValue("user@example.com")
    let email: String
    @FakeValue(Role.member)
    let role: Role
}
```

The value is type-checked before the property's type is known, so it needs a
type of its own: write `Role.member` rather than `.member`. It applies to a
declaration of one property, and on a `public` type it may reference only
public declarations, since it becomes a default argument.

A property whose type has no `fake()` of its own, such as a protocol, can
default to the fake of a conforming type with ``FakeValue(of:)``:

```swift
@Fakable
struct Canvas {
    @FakeValue(of: Circle.self)
    let shape: any Shape            // defaults to Circle.fake()
}
```

Name the type rather than writing `@FakeValue(Circle.fake())`: the argument is
type-checked before `@Fakable` has generated `Circle.fake()`, so that spelling
does not compile, while `Circle.self` compiles in every configuration and the
generated method calls `Circle.fake()` only where it exists.

## Generic types

A property whose type is a generic parameter becomes a **required** parameter,
since no value can be written for it:

```swift
@Fakable
struct Box<T> {
    let value: T
    let label: String
}

let box = Box.fake(value: 42)   // label defaults to ""
```

Types that merely involve a generic parameter without needing a value of it —
`[T]`, `T?` — keep their usual defaults of `[]` and `nil`.

For enums the same situation has no answer, because `fake()` takes no
parameters. A generic enum works as long as some case can be written — one with
no associated values, or one whose values are not generic. Only when *every*
case carries an associated value it cannot write — a generic parameter, a
closure, a tuple — does the macro report an error, rather than generating something that cannot compile.

## Access levels

The generated method carries the access level of its type:

| Declaration | Generated |
| --- | --- |
| `public struct` | `public static func fake(...)` |
| `package struct` | `package static func fake(...)` |
| `struct` / `internal struct` | `static func fake(...)` |
| `fileprivate struct` | `fileprivate static func fake(...)` |
| `private struct` | `fileprivate static func fake(...)` |

A `private` type is the one exception: its `fake()` is `fileprivate`. A
`private` member is visible only inside its type and that type's extensions in
the same file, so a `private fake()` could not be called even from the rest of
the file the type lives in. `fileprivate` is as visible as the type itself and
no more.

A `public fake()` works from another module even though the memberwise
initializer it calls is `internal` by default: only a signature has to be as
visible as the declaration itself, and the initializer appears only in the body.

## The compilation condition

By default every generated method is wrapped in `#if DEBUG`, so `fake()` exists
only where `DEBUG` is defined — Xcode's Debug configuration, `swift test`, and
`swift build` without `-c release`. Nothing from this macro reaches shipping
code.

``FakeCompilationCondition`` chooses a different guard:

```swift
@Fakable                                  // #if DEBUG (default)
@Fakable(condition: .custom("FAKING"))    // #if FAKING
@Fakable(condition: "FAKING")             // the same, written as the flag
@Fakable(condition: .always)              // no #if guard
```

`.custom` takes anything `#if` accepts, as a string literal, and a bare literal
is `.custom` of that literal. It is validated by
parsing `#if <condition>`, so a condition the compiler would reject is a
compile-time error rather than an `#if` that fails later. The value has to be
written literally at the attachment site, since the macro expands at compile
time.

## Errors

Attaching ``Fakable(condition:)`` to anything other than a struct or an enum is a
compile-time error, reported on the attribute itself:

```
'@Fakable' can only be applied to a struct or an enum
```

Classes, actors, and protocols all hit this. A class has no memberwise
initializer to forward to, which is the underlying reason.

A class or actor can still appear in a `@Fakable` model: write its `fake()` by
hand, in an extension under `#if DEBUG`, and properties of that type pick it up
through the `.fake()` fallback.

A struct whose body declares an `init` that cannot stand in for the memberwise
initializer is an error too, reported on that `init`.

A struct with no stored properties and an enum with no cases each warn instead:
the declaration is valid, and the attribute simply had nothing to do.

``FakeValue(_:)`` warns where `fake()` takes no parameter for the property or
the type is not `@Fakable`, and is an error on anything other than a property.
``FakeValue(of:)`` does the same, and is an error on a type not written
literally as `Type.self`.

``FakeCase()`` is an error on a case with a value the macro cannot write, on a
second marked case, on a declaration of several cases, and on anything other
than a case, and it warns in an enum without `@Fakable` and on a case inside
`#if`.

The `condition:` argument has two errors of its own, for a value that is not
written literally and for a condition `#if` would reject.
