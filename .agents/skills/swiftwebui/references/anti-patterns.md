# Anti-patterns: what agents get wrong, and the fix

Each entry shows a pattern seen in generated SwiftWebUI code and how to fix it.
When you review code, go through this list.

## 1. Inline CSS through `attribute("style", …)`

```swift
// ✗
Div { … }.attribute("style", "display:flex;flex-direction:column;gap:12px;padding:16px")

// ✓
VStack(spacing: .px(12)) { … }
    .padding(.px(16))
```

`style` is never a valid argument to `.attribute`. Every declaration in it has a
modifier, a layout view or a stylesheet rule.

## 2. A `Div` with flex modifiers where a stack would do

```swift
// ✗
Div { a; b }.display(.flex).alignItems(.center).gap(.px(8))

// ✓
HStack(alignment: .center, spacing: .px(8)) { a; b }
```

A `Div` with `.display(.flex)` is right only when the container is *not* a stack:
wrapping rows (`.flexWrap(.wrap)`), `justifyContent(.spaceBetween)` on an existing
element, or a grid with `gridTemplateColumns`. There is no `flexDirection`
modifier, because a direction is what `VStack`/`HStack` are for.

## 3. Hand-written stylesheet rules for things a modifier expresses

```css
/* ✗ styles.css */
.product-card { padding: 16px; border-radius: 12px; background: var(--panel); }
```

```swift
// ✓ a ViewModifier, applied with .card()
public struct Card: ViewModifier {
    public init() {}
    public func body(content: Content) -> some View {
        content.padding(.px(16)).cornerRadius(.px(12)).background(Color("var(--panel)"))
    }
}
```

The stylesheet is for selectors, pseudo-classes, media queries, keyframes and
custom property values. Everything else stays in Swift, where the shared lowerer
makes the static and the runtime output identical.

## 4. String CSS where a typed overload exists

```swift
// ✗
.background("#ffffff")
.border("1px solid #e5e5e5")
.padding("16px")
.foregroundStyle(Color("rgb(0,0,0)"))

// ✓
.background(.white)
.border(width: .px(1), color: .border)        // with `extension Color { static let border = Color("var(--border)") }`
.padding(.px(16))
.foregroundStyle(.black)
```

String overloads stay for values that are open-ended (gradients, transforms,
transitions, shadows, `gridTemplateColumns`, per-edge borders).

## 5. Colours and sizes scattered as literals

```swift
// ✗ the same hex value in twelve views
Text(name).foregroundStyle(.hex("#6b7280"))

// ✓ one token, backed by a custom property the stylesheet defines (and can switch for dark mode)
extension Color { static let muted = Color("var(--muted)") }
Text(name).foregroundStyle(.muted)
```

## 6. Truncating strings in Swift

```swift
// ✗
Text(name.count > 24 ? String(name.prefix(24)) + "…" : name)

// ✓
Text(name).lineLimit(1)
Text(summary).lineLimit(2, reservesSpace: true)
```

Only the browser knows the rendered width. Also: never put `.display(_:)` or
`.overflow(_:)` after `lineLimit` on the same view.

## 7. A heading made only from a font, or `semanticRole` in the wrong place

```swift
// ✗ looks like a heading, but is a <span> to screen readers and search engines
Text("Orders").font(.largeTitle)
// ✗ doesn't compile: semanticRole is a Text method, not a View modifier
Text("Orders").font(.largeTitle).semanticRole(.h1)

// ✓
Text("Orders").semanticRole(.h1).font(.largeTitle)
```

## 8. Clickable `Div`s

```swift
// ✗ no keyboard access, no focus ring, no button semantics
Div { Text("Open") }.cursor(.pointer)   // and nothing calls an action anyway

// ✓
Button(action: open) { Text("Open") }
Link("Open", destination: "/orders/\(id)")
```

## 9. Hand-built overlays and modals

```swift
// ✗
Div { panel }.position(.fixed).inset(.zero).zIndex(1000).background(Color("rgba(0,0,0,.4)"))

// ✓
content.sheet(isPresented: $isOpen) { panel }
```

```swift
// ✗ absolute positioning for a badge (collapses the parent, and needs zIndex)
Div { image; badge.position(.absolute).top(.px(8)).right(.px(8)).zIndex(2) }.position(.relative)

// ✓
image.overlay(alignment: .topTrailing) { badge.padding(.px(8)) }
```

## 10. SwiftUI API that doesn't exist here

| ✗ | ✓ |
|---|---|
| `.padding()` | `.padding(.px(16))` |
| `VStack(spacing: 8)` | `VStack(spacing: .px(8))` |
| `.frame(maxWidth: .infinity, alignment: .leading)` | `.frame(maxWidth: .percent(100))`, with alignment from the parent stack |
| `.foregroundColor(…)` | `.foregroundStyle(…)` |
| `.fontWeight(.semibold)` | `.font(.system(size: 17, weight: .semibold))` |
| `.cornerRadius(8)` | `.cornerRadius(.px(8))` |
| `.onTapGesture {}` | `Button` |
| `List { }` / `ScrollView { }` | `VStack { ForEach … }` / `.overflow(.auto)` + a height |
| `TextField("Name", text: $name)` | `Input().attribute("type", "text").attribute("name", "name")` |
| `Image(systemName: "cart")` | `Image("icons/cart.svg", alt: "")` |
| `.animation(.easeInOut)` | `.transition("opacity 200ms ease")` |
| `ForEach(items, id: \.id)` | `ForEach(items, id: { $0.id })` |
| `@Environment(\.colorScheme)` | `@Environment(SomeKey.self)`. Colour scheme belongs in CSS (`color-scheme`, `prefers-color-scheme`). |
| `.id(item.id)` to force a fresh view | `.id` is the HTML id. Use `ForEach(id:)` / `.task(id:)`, or an `if`/`else` branch. |
| `AnyView(…)` | `@ViewBuilder`, `Group`, generics |

## 11. Unkeyed lists with stateful rows

```swift
// ✗ deleting row 0 moves row 1's @State onto row 0
ForEach(lines) { line in QuantityStepper(line: line) }     // when Line is not Identifiable

// ✓
ForEach(lines, id: { $0.sku }) { line in QuantityStepper(line: line) }
```

Never use the array index as the id.

## 12. Data loading in `init` or `body`

```swift
// ✗
init() { Task { shop = await load() } }

// ✓
.task { shop = await load() }
```

## 13. Presenting runtime-only behaviour as if it works statically

`.task`, `.onAppear`, `.onChange`, `onKeyDown`, `onDrag`/`onDrop`, modal `Dialog`,
`.sheet` and `transition(enter:exit:)` do nothing in `HTMLRenderer` output. In
static examples and README snippets, say so or leave them out.

## 14. Working around a missing CSS feature inside SwiftWebUI

```swift
// ✗ in the library
styles.append(.init(name: "text-wrap", value: "balance"))   // a CSS property spelled as a string
func textWrap(_ value: String) -> ModifiedView<Self> { attribute("style", "text-wrap:\(value)") }

// ✓
// 1. Add `TextWrap` / `TextWrapValue` to SwiftCSS, under the CSS name.
// 2. Then add a modifier (with SwiftUI's name if SwiftUI has the concept), a ViewModifierNode case,
//    and lowering in ViewNodeToWebNodeLowerer. See the swiftwebui-contributing skill.
```

In application code, use a class and a stylesheet rule until SwiftCSS and
SwiftWebUI have the typed API.
