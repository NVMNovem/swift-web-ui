---
name: swiftwebui
description: Write, review or fix web UI built with SwiftWebUI — Swift files that import SwiftWebUI, SwiftWebUIStatic or SwiftWebUIRuntime, including pages, components, App/Page entry points, README/DocC examples and tests. Use it whenever styling, layout, text, forms, dialogs, lists, state or lifecycle are involved, and before writing any CSS, `.attribute("style", …)`, `.class(…)` hook or string-valued modifier. It picks the right SwiftUI-shaped view or modifier instead of hand-written CSS, and lists the places where SwiftWebUI deliberately differs from SwiftUI.
---

# SwiftWebUI: SwiftUI outside, HTML and CSS inside

SwiftWebUI lets you write browser UI the way you write SwiftUI. Every view and
modifier lowers to plain HTML and CSS through SwiftHTML and SwiftCSS. **You do not
write that CSS.** You state intent with views and modifiers. The library emits
every declaration the intent needs, including the companions that only work
together.

The two most common mistakes are:

1. **Writing CSS by hand.** This means inline `style` attributes, `<style>`
   strings, CSS strings passed where a typed overload exists, or a `div` with
   `display: flex` where a stack would do.
2. **Writing SwiftUI that doesn't exist here.** This means `.padding()` with no
   argument, `VStack(spacing: 16)`, `ForEach(items, id: \.id)`, `.foregroundColor`,
   `List`, `TextField`, `.onTapGesture`, or `.id(x)` used for view identity.

Read [references/anti-patterns.md](references/anti-patterns.md) whenever you review
or fix existing code.

## The styling ladder

To get a visual result, go down this list and **stop at the first rung that can
express it**. Skipping a rung is a bug.

1. **A layout view.** `VStack`, `HStack`, `ZStack`, `Grid`, `Spacer`, `Group`, or
   `.overlay {}` / `.background {}`. Don't use `Div` + `.display(.flex)` to build a
   stack.
2. **A SwiftUI-named modifier.** `padding`, `frame`, `font`, `bold`,
   `foregroundStyle`, `background`, `cornerRadius`, `clipShape(.capsule)`,
   `border(width:style:color:)`, `shadow`, `opacity`, `lineLimit`, `overlay`,
   `sheet`, `buttonStyle`.
3. **A typed web-named modifier,** for concepts SwiftUI doesn't have: `display`,
   `alignItems`, `justifyContent`, `flexGrow`, `gap`, `position`, `inset`,
   `zIndex`, `overflow`, `objectFit`, `aspectRatio`, `whiteSpace`, `textOverflow`,
   `cursor`, `pointerEvents`, and so on. They take SwiftCSS values (`.center`,
   `.hidden`, `.px(8)`), not strings.
4. **Reuse.** Package a repeated set of modifiers as a `ViewModifier` with a
   `View` extension (`.card()`). Package repeated values as SwiftCSS tokens
   (`extension Color { static let panel = Color("var(--panel)") }`). For buttons,
   use a `ButtonStyleToken`.
5. **The application stylesheet,** for what an element-level declaration can't
   say: selectors, `:hover`/`:focus-visible`, media queries, `@keyframes`, the
   values of custom properties, and the enter/exit classes of
   `.transition(enter:exit:durationMilliseconds:)`. Hook it up with `.class("name")`
   and install it with `Page { … }.stylesheet(.external("styles.css"))`. A
   data-driven theme can use `.stylesheet(.inline(…))`.
6. **String-valued overloads, as an escape hatch.** Use these only where the CSS
   value is genuinely open-ended: `background("linear-gradient(…)")`,
   `transform("…")`, `transition("…")`, `backdropFilter("…")`,
   `gridTemplateColumns("repeat(3, minmax(0, 1fr))")`, `shadow("0 8px 24px …")`, and
   `border(.bottom, "1px solid …")` (per-edge borders only take strings).

**Never:**

- `.attribute("style", …)`
- `Element("style")`
- HTML strings inside a view
- `RawProperty` or `CSSDeclaration` in application views (`ButtonStyleToken`
  declarations are the one exception)
- a CSS string where a typed overload exists

If a rung-3 modifier you need doesn't exist, **don't fake it**. In application
code, go to rung 5 (a class plus a stylesheet rule). In the library itself, the
CSS property has to be added to SwiftCSS first; use the `swiftwebui-contributing`
skill and report what is missing.

## SwiftUI habits that don't compile or don't mean the same thing

| SwiftUI habit | SwiftWebUI |
|---|---|
| `.padding()` / `.padding(16)` | `.padding(.px(16))`, `.padding(.horizontal, .px(16))`. There is always an explicit `Length`. |
| `VStack(spacing: 12)` | `VStack(alignment: .leading, spacing: .px(12))` |
| `.frame(maxWidth: .infinity)` | `.frame(maxWidth: .percent(100))` or `.width(.percent(100))`. `frame` only has `width:height:maxWidth:`, with no alignment. |
| `.foregroundColor(.red)` | `.foregroundStyle(.red)`. This is a SwiftCSS `Color`. |
| `.fontWeight(.semibold)` | `.font(.system(size: 17, weight: .semibold))` or `.bold()` |
| `Text("x").font(.title).semanticRole(.h1)` | `Text("x").semanticRole(.h1).font(.title)`. `semanticRole` only exists on `Text`, so put it first. |
| `ForEach(items, id: \.id)` | `ForEach(items, id: { $0.id })`. Embedded Swift has no key paths. |
| `.id(item.id)` to reset identity | `.id("x")` sets the **HTML `id` attribute**. For identity, use `ForEach(…, id:)` or `.task(id:)`. |
| `AnyView`, `any View`, `[AnyView]` | `@ViewBuilder`, `if`/`else`, `Group`, or a generic parameter. There is no type erasure. |
| More than 10 children in a builder | Nest them in a `Group` or a stack. |
| `private struct Row: View` | `struct Row: View` (internal). Private views and private `some View` helpers fail in Embedded Swift. In a release build, `View` extensions and `ViewModifier`s that return `some View` must also be `public`. |
| `.onTapGesture { }` | `Button(action:) { label }`. You get a real `<button>` with focus and a keyboard. |
| `List`, `ScrollView`, `NavigationStack`, `TextField`, `Toggle`, `Picker` | These don't exist. Use stacks + `ForEach`, `.overflow(.auto)`, `Link`, `Input()`/`TextArea()` + `.attribute(…)`. |
| `Image(systemName:)` | `Image("path/icon.svg", alt: "…")`, or `Element("svg") { … }` |
| `.animation(…)` | `.transition("opacity 200ms ease")` for a property change. `.transition(enter:exit:durationMilliseconds:)` for appearing and leaving. |
| `.environment(\.accent, .red)` | `.environment(AccentKey.self, .red)` and `@Environment(AccentKey.self)` |
| `.zIndex` to stack layers | `ZStack` / `.overlay {}` paint in document order, so no zIndex is needed. |
| A hand-made modal (`position: fixed` + zIndex) | `.sheet(isPresented:)` or `Dialog(isPresented:isModal:)`. You get the top layer, a backdrop, a focus trap and Escape handling. |

## Values: `Length` and `Color` come from SwiftCSS

- `Length`: `.px(Int)`, `.rem(Double)`, `.em(…)`, `.percent(…)`, `.vh(…)`, `.vw(…)`,
  `.fr(…)`, `.ch(…)`, `.lh(…)`, `.zero`, `.auto`. Note that `.px` takes an **`Int`**.
  A string literal (`"1.5px"`) works, but prefer the typed form.
- `Color`: `.white`, `.black`, `.red`, `.green`, `.blue`, `.clear`, `.hex("#0a84ff")`,
  `.rgb(red:green:blue:)`, `.rgba(red:green:blue:alpha:)`, `Color("var(--accent)")`.
- `Font`: `.largeTitle`, `.title`, `.title2`, `.title3`, `.headline`,
  `.subheadline`, `.body`, `.callout`, `.footnote`, `.caption`, `.caption2`, and
  `.system(size:weight:design:)`.
- `LineHeightValue`: `.multiple(1.6)` (unitless), `.length(.px(24))`, `.percent(150)`,
  `.normal`.
- Design tokens belong in a `Color`/`Length` extension that points at CSS custom
  properties. Define the custom properties once in the application stylesheet
  (`:root { --panel: … }`). Don't scatter hex values through views.

## Text

- A **string literal** is a localization key: `Text("cart.title")`,
  `Button("Order")`. A **`String` value** is shown as written: `Text(product.name)`.
  `Text(verbatim: "…")` shows a literal without localizing it.
- Meaning and look are separate: `.semanticRole(.h1)` picks the element
  (`h1`–`h6`, `p`, `span`) and `.font(.largeTitle)` picks the look. Use both for a
  heading.
- **Truncate in CSS, not in Swift.** Use `.lineLimit(1)` / `.lineLimit(2)` /
  `.lineLimit(2, reservesSpace: true)` / `.lineLimit(1...3)`. For a single line you
  can also use `.whiteSpace(.nowrap).overflow(.hidden).textOverflow(.ellipsis)`.
  Never use `String(name.prefix(20)) + "…"`.
- `lineLimit` sets `display` and `overflow` itself. Don't follow it with
  `.display(_:)` or `.overflow(_:)` on the same view.

## Recommended shape of a view

```swift
import SwiftWebUI

extension Color {
    static let panel = Color("var(--panel)")
    static let muted = Color("var(--muted)")
}

// Public: in an Embedded release build a non-public `some View` in a generic
// context (a `View` extension, a modifier) is refused.
public struct Card: ViewModifier {
    public init() {}

    public func body(content: Content) -> some View {
        content
            .padding(.px(16))
            .background(.panel)
            .cornerRadius(.px(12))
            .shadow("0 8px 24px rgba(0, 0, 0, 0.08)")
    }
}

public extension View {
    func card() -> some View { modifier(Card()) }
}

struct ProductRow: View {
    let product: Product
    let onAdd: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: .px(12)) {
            Image(product.imageURL, alt: "")
                .frame(width: .px(56), height: .px(56))
                .objectFit(.cover)
                .cornerRadius(.px(8))

            VStack(alignment: .leading, spacing: .px(4)) {
                Text(product.name)
                    .semanticRole(.h3)
                    .font(.headline)
                    .lineLimit(1)
                Text(product.details)
                    .font(.subheadline)
                    .foregroundStyle(.muted)
                    .lineLimit(2, reservesSpace: true)
            }
            .flexGrow(1)

            Button("product.add", action: onAdd)
                .buttonStyle(.primary)
        }
        .card()
    }
}

struct ProductList: View {
    let products: [Product]
    @State private var basket: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: .px(12)) {
            Text("products.title").semanticRole(.h2).font(.title2)
            ForEach(products, id: { $0.sku }) { product in
                ProductRow(product: product) { basket.append(product.sku) }
            }
        }
        .frame(maxWidth: .px(720))
        .margin(.horizontal, .auto)
    }
}
```

## Where the code runs: static, runtime, or both

- `import SwiftWebUI` is for shared views. It stays Embedded-compatible: no
  Foundation, no `any Error`, no `weak`, no `@MainActor`.
- `import SwiftWebUIStatic` renders HTML/CSS/JS (`HTMLRenderer`, `WebDocument`,
  `PreviewExporter`) and re-exports the core.
- `import SwiftWebUIRuntime` gives you `@main struct MyApp: App { var body: some Scene { Page { Root() }.stylesheet(.external("styles.css")) } }`.
- Some APIs only work in the browser runtime: `.task`/`.onAppear`/`.onChange`
  actions, `onKeyDown`, `onDrag`/`onDrop`, modal `Dialog`/`.sheet`, and
  enter/exit transitions. A static render emits markup but runs nothing. Don't
  present these as working in a static example.
- `RemoteList` and the `.set(binding, to:)`/`setState` client-state actions are
  static-only.

## References

Load these only when the task needs them:

- [references/modifiers.md](references/modifiers.md) covers every modifier, grouped
  by intent, with its signature and a "CSS you were about to write → modifier"
  lookup.
- [references/views.md](references/views.md) covers every view and its
  initializers: containers, text, controls, forms, `Table`, `TabView`, `Dialog`,
  and `Element`.
- [references/state-and-lifecycle.md](references/state-and-lifecycle.md) covers
  `@State`, `Binding`, `@Environment`, `ForEach` identity, `.task`, `onChange`,
  `@Observable`, and the Embedded Swift rules.
- [references/anti-patterns.md](references/anti-patterns.md) has before/after
  fixes for the mistakes agents make most often.

## Before you finish

- Search what you wrote for `attribute("style"`, `<style`, `RawProperty`,
  `display(.flex)`, `"px"` strings, hex colours and `.prefix(`. Each hit has to
  justify itself against the ladder above.
- If you're inside the swift-web-ui repository and unsure whether an API exists,
  check `Sources/SwiftWebUI/Backend/Extensions/View/` and
  `Sources/SwiftWebUI/Backend/Models/Views/`. Don't invent API.
- To change the library itself (a new modifier, view or lowering), switch to the
  `swiftwebui-contributing` skill.
