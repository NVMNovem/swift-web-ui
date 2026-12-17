# State, environment, lifecycle and Embedded Swift rules

## State and bindings

```swift
struct Counter: View {
    @State private var count = 0

    var body: some View {
        Button("Pressed \(count) times") { count += 1 }
    }
}
```

- `@State` is owned by the mounted root and keyed on the view's **structural
  position**. It survives rebuilds at any depth, and it resets when the position
  changes. For example, flipping an `if`/`else` gives the new branch fresh state.
- A state binds lazily, the first time `body` reads it. If you write a state from
  an action but only read it on some branches, read it unconditionally somewhere
  in `body`.
- `$value` is a `Binding<Value>`, which you pass to `TabView`, `Dialog`, `.sheet`,
  `Table(sort:)`, and so on.
- Every write before the next animation frame is merged into **one** rebuild, so
  you don't need to batch writes yourself.
- A static render has no slot store, so every state is per-instance and just
  shows its initial value.

## Observable models and the environment

```swift
import SwiftObservation   // not Apple's Observation: this one also builds for Embedded

@Observable
final class Basket {
    var lines: [Line] = []
}

struct AccentKey: EnvironmentKey {
    static let defaultValue = Color("var(--accent)")
}

struct Root: View {
    let basket = Basket()

    var body: some View {
        Shop()
            .environment(basket)                 // objects are keyed by type
            .environment(AccentKey.self, .blue)  // values are keyed by EnvironmentKey type
    }
}

struct BasketBadge: View {
    @Environment(Basket.self) private var basket
    @Environment(AccentKey.self) private var accent

    var body: some View {
        Text("\(basket.lines.count)").foregroundStyle(accent)
    }
}
```

There are no key paths: `@Environment(\.x)` doesn't exist.
`@Environment(LocaleIdentifier.self)` reads the locale.

## Lifecycle

```swift
VStack { … }
    .task { shop = await service.shop() }              // starts on appear, cancelled on disappear
    .task(id: query) { results = await search(query) } // restarts when the id changes
    .onAppear { … }
    .onDisappear { … }
    .onChange(of: selection) { old, new in … }
```

- Lifecycle actions run *after* the DOM shows the build, never inside `body`.
  Load data in `.task`, not in `init` or `body`.
- They only run in the browser runtime. A static render runs none of them.
- Tasks aren't isolated to an actor, because Embedded Swift has no `@MainActor`.

## Application entry point

```swift
import SwiftWebUI
import SwiftWebUIRuntime

@main
struct ShopApp: App {
    var body: some Scene {
        Page { RootView() }
            .stylesheet(.external("styles.css"))   // app-wide CSS: tokens, :hover, @media
    }
}
```

Static rendering instead:

```swift
import SwiftWebUIStatic

let rendered = HTMLRenderer().renderView(LandingPage())
let document = WebDocument(renderedView: rendered, stylesheetPath: "styles.css", scriptPath: "app.js")
let html = document.htmlString(prettyPrinted: false)
let css = rendered.cssString(prettyPrinted: false)
```

## Embedded Swift rules (shared views and runtime apps)

The same code builds with Embedded Swift, which has no reflection, no key paths and
no existentials of `View`. So:

- No `AnyView`, `any View`, `[any View]` or `as? SomeView`. Use `@ViewBuilder`,
  generics, `if`/`else`, `Group`.
- No key paths: `ForEach(id: { $0.id })`, `@Environment(Key.self)`.
- No `private`/`fileprivate` views or `some View` helpers. In a release build,
  `View` extensions and `ViewModifier`s returning `some View` must be `public`.
- No Foundation in shared code. Use typed `throws(MyError)` instead of
  `any Error`, no `weak`, and a global actor of your own instead of `@MainActor`.
- `@Observable` comes from `SwiftObservation`.
- Every `ForEach` iteration produces the same view type.

## Localization

- A string literal in `Text`, `Button` or `Link` is a catalog key. A `String` value
  is shown as written. `Text(verbatim:)` shows a literal as written.
- Interpolation is pluralised per locale: `Text("\(count) items")`.
- Set it at the root: `.localizationCatalog(.localizable).locale("nl-BE")`. The
  locale is always explicit; the browser's locale is never read.
