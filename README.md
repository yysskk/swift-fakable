# swift-fakable

[![Test](https://github.com/yysskk/swift-fakable/actions/workflows/test.yml/badge.svg)](https://github.com/yysskk/swift-fakable/actions/workflows/test.yml)
[![Coverage](https://codecov.io/gh/yysskk/swift-fakable/graph/badge.svg)](https://codecov.io/gh/yysskk/swift-fakable)
[![Release](https://img.shields.io/github/v/release/yysskk/swift-fakable)](https://github.com/yysskk/swift-fakable/releases)
[![Swift](https://img.shields.io/badge/Swift-6.0%20%7C%206.2%20%7C%206.4-orange.svg)](https://swift.org)
[![Platforms](https://img.shields.io/badge/Platforms-macOS%20%7C%20iOS%20%7C%20tvOS%20%7C%20watchOS%20%7C%20visionOS-blue.svg)](https://developer.apple.com)
[![License](https://img.shields.io/github/license/yysskk/swift-fakable)](LICENSE)

`swift-fakable` provides a `@Fakable` macro that generates a `fake()` factory method for test fixtures.

- A test names only the values it cares about; every other parameter has a default.
- Generated methods are emitted inside `#if DEBUG` by default; the `condition:` argument selects a different compilation condition, or none (see [Choosing When Fixtures Are Compiled](#choosing-when-fixtures-are-compiled)).
- Works on both structs (one parameter per stored property) and enums (returns a representative case).

## Installation

Add the package:

```swift
dependencies: [
    .package(url: "https://github.com/yysskk/swift-fakable.git", from: "0.3.0")
]
```

Add `Fakable` to your target:

```swift
.target(
    name: "YourTarget",
    dependencies: ["Fakable"]
)
```

> [!NOTE]
> The first time you build a target that uses `@Fakable`, Xcode shows a
> "trust macro" prompt. Choose **Trust & Enable** to allow the macro to run.
> On the command line, `swift build` runs macros without prompting.

## Quick Start

```swift
import Fakable

@Fakable
struct Item {
    let itemID: String
    let name: String?
    let price: Int
}

@Fakable
enum Status {
    case active
    case inactive
}

let item = Item.fake()
#expect(item.itemID == "")
#expect(item.name == nil)
#expect(item.price == 0)

// Override only what the test is about.
let sale = Item.fake(itemID: "item-1", price: 500)
#expect(sale.itemID == "item-1")
#expect(sale.price == 500)

#expect(Status.fake() == .active)
```

## What Gets Generated

### Structs

`@Fakable` generates a `static func fake(...)` with one parameter per stored
property, in declaration order, each defaulted by its type:

```swift
@Fakable
struct Person {
    let name: String
    let age: Int
}

// expands to:
#if DEBUG
static func fake(
    name: String = "",
    age: Int = 0
) -> Self {
    Self(
        name: name,
        age: age
    )
}
#endif
```

The method calls the struct's memberwise initializer, so it is available
wherever that initializer is.

### Enums

`@Fakable` generates a `static func fake()` that returns one case:

```swift
@Fakable
enum Status {
    case active
    case inactive
}

// expands to:
#if DEBUG
static func fake() -> Self {
    .active
}
#endif
```

When that case carries associated values, they become parameters, each
defaulted by its type the way a struct's stored properties are:

```swift
@Fakable
enum Connection {
    case connected(host: String, port: Int)
}

// expands to:
#if DEBUG
static func fake(
    host: String = "",
    port: Int = 0
) -> Self {
    .connected(host: host, port: port)
}
#endif

Connection.fake()                      // .connected(host: "", port: 0)
Connection.fake(host: "example.com")   // .connected(host: "example.com", port: 0)
```

A value the case declares no label for is passed positionally, so
`case tapped(String, at: Int)` gives `fake(_ value0: String = "", at: Int = 0)`.

## Default Values

| Type | Default |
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
| `Array` (`[T]` or `Array<T>`), `ArraySlice`, `ContiguousArray` | `[]` |
| `Dictionary` (`[K: V]` or `Dictionary<K, V>`) | `[:]` |
| `Set` (`Set<T>`) | `[]` |
| `Optional` (`T?`, `T!`, or `Optional<T>`) | `nil` |
| a generic parameter of the type | none — the parameter is required |
| a closure, tuple, `any P`, `P & Q`, or metatype | none — the parameter is required |
| any other named type | `.fake()` |

Every default is deterministic, so two fakes of the same model are equal where
the model is `Equatable`.

Sugar and longhand name the same type, so `[String]` and `Array<String>` both
take `[]`, and `String?` and `Optional<String>` both take `nil`. A module
qualifier is dropped as well: `Swift.String` and `Foundation.Date` take the
defaults `String` and `Date` take.

A generic parameter has no value the macro could write, so `fake()` asks for it
instead:

```swift
@Fakable
struct Box<T> {
    let value: T
    let label: String
}

let box = Box.fake(value: 42)   // label defaults to ""
```

`[T]` and `T?` still default to `[]` and `nil`, since those need no `T`.

The `.fake()` fallback is what makes nested models compose: a property of type
`Address` resolves to `Address.fake()`, so `Address` needs `@Fakable` too.

```swift
@Fakable
struct Address {
    let city: String
}

@Fakable
struct User {
    let name: String
    let address: Address   // defaults to Address.fake()
}

let user = User.fake(address: .fake(city: "Tokyo"))
```

For a type you cannot attach the macro to — one from another module, a class, or
an actor — conform it to `FakeProvider` instead. The protocol is the `.fake()`
contract written down: one `static func fake() -> Self`, checked by the compiler
and usable from generic code.

```swift
import CoreLocation
import Fakable

extension CLLocationCoordinate2D: FakeProvider {
    public static func fake() -> Self {
        Self(latitude: 0, longitude: 0)
    }
}

@Fakable
struct Place {
    let name: String
    let coordinate: CLLocationCoordinate2D   // defaults to .fake()
}
```

Return a value that does not change between two calls, the way the defaults
above do. A `@Fakable` type does not conform on its own, and nothing needs it
to: its `fake()` is guarded by a compilation condition while a conformance holds
in every configuration.

The same table applies to an enum case's associated values.

## Overriding a Default

When a type's default is not a useful starting point, mark the property with
`@FakeValue` and `fake()` defaults to that value instead. It works on a `let`,
which cannot declare a value of its own:

```swift
@Fakable
struct User {
    @FakeValue("user@example.com")
    let email: String
    @FakeValue(Role.member)
    let role: Role
}

User.fake().email               // "user@example.com"
User.fake(email: "a@b.c").email // an explicit argument still wins
```

`@FakeValue` takes precedence over a declared value and over the type's
default. The value is type-checked on its own, before the property's type is
known, so it needs a type of its own: write `Role.member` rather than
`.member`. Like any attached peer macro it applies to a declaration of one
property, so split `let width, height: Int` to give each its own value.

A property whose type has no `fake()` of its own, such as a protocol, can
default to the fake of a type that conforms to it with `@FakeValue(of:)`:

```swift
protocol Shape { ... }

@Fakable
struct Circle: Shape { ... }

@Fakable
struct Canvas {
    @FakeValue(of: Circle.self)
    let shape: any Shape            // defaults to Circle.fake()
}
```

Name the type rather than writing `@FakeValue(Circle.fake())`. An attribute's
argument is type-checked before `@Fakable` has generated `Circle.fake()`, so
that spelling does not compile; `Circle.self` does, and the generated `fake()`
calls `Circle.fake()` only where it exists.

## Choosing When Fixtures Are Compiled

By default `fake()` is wrapped in `#if DEBUG`, so it never ships in a release
build. When a fixture has to exist elsewhere — a test-support module built in the
release configuration, SwiftUI preview data, or a UI-test host app — pass a
`condition:`:

```swift
@Fakable                                     // #if DEBUG (default)
struct Item { ... }

@Fakable(condition: .custom("FAKING"))       // #if FAKING
struct Order { ... }

@Fakable(condition: "FAKING")                // the same, written as the flag
struct Receipt { ... }

@Fakable(condition: .always)                 // no #if guard
struct PreviewData { ... }
```

- `.debug` — wraps `fake()` in `#if DEBUG`. This is the default.
- `.custom("CONDITION")` — wraps it in `#if CONDITION`. The condition is
  anything `#if` accepts, spelled as a string literal: a flag (`"FAKING"`), or
  an expression built from identifiers, `true` / `false`, `!`, `&&`, `||`,
  parentheses, and platform checks (`"DEBUG || UITESTS"`,
  `"os(iOS) && !RELEASE"`, `"canImport(XCTest)"`). Define each flag in every
  target that needs the fixture: `SWIFT_ACTIVE_COMPILATION_CONDITIONS` in Xcode,
  or `.define("FLAG")` under `swiftSettings` in a package manifest.
- `.always` — emits `fake()` with no `#if` guard, in every build configuration.
  Use this deliberately, for example in a test-support module that is never
  linked into a shipping product.
- A bare string literal is `.custom` of that literal, so
  `condition: "FAKING"` and `condition: .custom("FAKING")` are the same
  condition.

The condition must be written literally at the attachment site — the macro
expands at compile time and cannot read a value computed at run time.

## Supported Features

- Structs with any number of stored properties
- Enums with or without associated values
- Access-level-aware generation, `private` through `public`, including `package`
- Optional and implicitly unwrapped optional properties
- Arrays, array slices, contiguous arrays, dictionaries, and sets, in bracket
  sugar or longhand generic spelling
- Foundation value types: `Date`, `UUID`, `URL`, `Data`, `Decimal`, `TimeInterval`
- Geometry types — `CGPoint`, `CGSize`, `CGRect`, `CGVector` — and `Duration`
- Nested `@Fakable` types through the `.fake()` fallback, and types you do not
  own through `FakeProvider`
- Labeled and unlabeled associated values, as the parameters an enum's
  `fake()` takes
- Generic structs and enums
- Per-property defaults with `@FakeValue`, including another type's fake for a
  protocol-typed property, and the enum case with `@FakeCase`
- Configurable compilation condition (`condition:` — `#if DEBUG` by default, a custom condition, or no guard)

## Behavioral Notes

- The generated method is wrapped in `#if DEBUG` unless `condition:` says
  otherwise.
- Struct parameters keep the declaration order of the stored properties, and the
  body forwards them to the memberwise initializer by label. One declaration can
  introduce several of them: `let x, y: Int` yields a parameter each.
- A stored property inside `#if` is a parameter only in the configurations
  that declare it: each clause gets a `fake()` of its own, and a block without
  `#else` gains one for the configuration where no clause holds.
- A stored property that declares its own value (`var page: Int = 1`) still gets
  a parameter, defaulted to that value. A `public fake()` uses the value only
  when it is a literal, and the type's default otherwise.
- For enums, a case **without** associated values is preferred no matter where it
  appears in the declaration, because it needs no values invented for it:

  ```swift
  @Fakable
  enum UserRole {
      case user(id: String)
      case guest              // fake() returns .guest
      case admin(id: String, level: Int)
  }
  ```

- Only when every case has associated values does the first case win, with each
  value filled in from the default table:

  ```swift
  @Fakable
  enum Account {
      case user(id: String)                  // fake() returns .user(id: "")
      case admin(id: String, level: Int)
  }
  ```

- Mark a case `@FakeCase` to have `fake()` return it instead:

  ```swift
  @Fakable
  enum Status {
      case unknown
      @FakeCase
      case active             // fake() returns .active
  }
  ```

- An enum with no cases generates nothing, and neither does a struct with no
  stored properties. Both warn, since the attribute had no effect.

## Diagnostics and Limitations

Most of the diagnostics below carry a Fix-It, so Xcode offers the repair in one
click: **Remove '@FakeCase'** or **Remove '@FakeValue'** for a marker that has
no effect where it is, and **Replace with '.debug'** for a `condition:` the
macro cannot read.

- `@Fakable` can only be applied to a struct or an enum. Applying it to a class,
  actor, or protocol is a compile-time error reported on the attribute itself. A
  class or actor can still appear in a `@Fakable` model: conform it to
  `FakeProvider` and its properties pick that up through `.fake()`.
- `fake()` takes exactly the parameters the memberwise initializer takes, since
  that is what its body calls. Type-level (`static`) properties, computed
  properties, and constants that already have a value are left out for that
  reason, while a `willSet` or `didSet` observer leaves a property stored and so
  keeps its parameter.
- A struct that declares an `init` in its body has no memberwise initializer,
  so `@Fakable` reports an error on that `init` unless it takes exactly the
  stored properties as labels, in order. Declare a custom `init` in an
  extension to keep the memberwise one.
- Only stored properties with an **explicit type annotation** get a parameter.
  A property whose type is inferred (`let count = 0`) is skipped, because the
  macro reads the syntax tree and has no type information to work from. Annotate
  the property to include it.
- The `.fake()` fallback is emitted for any other type written as a name. If
  that type has no `fake()`, the error surfaces at compile time in the generated
  code; add `@Fakable` to it, conform it to `FakeProvider`, or pass an explicit
  value at the call site. A
  closure, tuple, `any P`, `P & Q`, or metatype has no `fake()` to call, so its
  parameter is required instead, and a closure parameter is marked `@escaping`.
  Give a protocol-typed property a default with `@FakeValue(of:)`.
- Types are matched by their written spelling, so a type alias for `String`
  resolves to `.fake()` rather than `""`, and a type of your own named `Date`
  or `URL` takes the Foundation default rather than `.fake()`. The spelling is
  read from the syntax tree rather than from the text, so sugar and longhand
  agree (`[String]` and `Array<String>`), and a `Swift.` or `Foundation.`
  qualifier is dropped. A type nested in one of your own, such as
  `Models.Date`, keeps the `.fake()` fallback.
- An enum is an error only when *every* case carries an associated value the
  macro cannot write, such as a generic parameter or a closure. `fake()` could
  ask for such a value, but then it could not be called with no arguments, and
  `.fake()` — how a nested model reaches it — passes none. Rather than pick a
  case arbitrarily and make every call site fill it in, the macro reports it. A
  case with no associated values, or one whose values can all be written, is
  used instead.
- The only argument `@Fakable` accepts is `condition:`, and its value must be
  written literally as `.debug`, `.always`, or `.custom("CONDITION")` with a
  string literal. Anything else is a compile-time error, as is a condition
  `#if` would reject.

## Troubleshooting

- **`fake()` can't be found.** By default the generated method lives inside
  `#if DEBUG`, so it only exists in debug builds. Reference it from test targets
  or debug configurations — or pass a `condition:` when the fixture is needed in
  other configurations (see
  [Choosing When Fixtures Are Compiled](#choosing-when-fixtures-are-compiled)).
  For `.custom("CONDITION")`, make sure every flag it names is defined in the
  target that uses the fixture.
- **"Macro expansion" / trust prompt in Xcode.** Choose **Trust & Enable** the
  first time you build a target that uses `@Fakable` (see the note in
  [Installation](#installation)).
- **`value of type 'X' has no member 'fake'`.** A property of type `X` fell
  through to the `.fake()` default. Add `@Fakable` to `X`, conform `X` to
  `FakeProvider` when you cannot, or pass a value for that parameter explicitly.
- **A property is missing from `fake()`.** It most likely has no explicit type
  annotation, or it is computed. See [Diagnostics and Limitations](#diagnostics-and-limitations).

## Documentation

- [Docs index](docs/README.md)
- [Advanced usage and generation rules](docs/advanced-usage.md)
- [Changelog](CHANGELOG.md)
- [Contributing](CONTRIBUTING.md)

## Requirements

- Swift 6.0+
- macOS 10.15+ / iOS 13+ / tvOS 13+ / watchOS 6+ / visionOS 1+

## License

MIT
