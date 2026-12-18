# SwiftWebUI modifier reference

Every modifier here is available on any `View`. Each one stores intent, and
`ViewNodeToWebNodeLowerer` turns that intent into SwiftCSS declarations or HTML
attributes. Value types (`Length`, `Color`, `DisplayValue`, `OverflowValue`, …)
come from SwiftCSS. Use their static members (`.px(8)`, `.center`, `.hidden`),
not strings.

Source of truth in the repository:
`Sources/SwiftWebUI/Backend/Extensions/View/*.swift`. If a modifier isn't listed
there, it doesn't exist.

## "I was about to write this CSS…" → use this instead

| CSS you were about to write | SwiftWebUI |
|---|---|
| `display:flex; flex-direction:column; gap:12px` | `VStack(spacing: .px(12)) { … }` |
| `display:flex; gap:8px; align-items:center` | `HStack(alignment: .center, spacing: .px(8)) { … }` |
| `align-items:flex-start` on a column | `VStack(alignment: .leading) { … }` |
| `display:grid` with children overlapping | `ZStack { … }`, `.overlay { … }`, `.background { … }` |
| `flex: 1 1 auto` spacer element | `Spacer()` |
| `display:grid; grid-template-columns:…; gap:…` | `Grid(spacing: .px(12)) { … }`, or `Div { … }.display(.grid).gridTemplateColumns("repeat(3, 1fr)").gap(.px(12))` |
| `padding:16px` / `padding: 0 16px` | `.padding(.px(16))` / `.padding(.horizontal, .px(16))` |
| `margin: 0 auto` | `.margin(.horizontal, .auto)` |
| `width / height / max-width` | `.frame(width:height:maxWidth:)`, `.width`, `.minWidth`, `.maxWidth`, `.height`, `.minHeight`, `.maxHeight` |
| `color:` | `.foregroundStyle(Color)` |
| `background-color:` | `.background(Color)` |
| `background: linear-gradient(…)` | `.background("linear-gradient(…)")`. A string is the escape hatch here. |
| `font-size; font-weight; font-family` | `.font(.headline)` / `.font(.system(size: 15, weight: .medium, design: .monospaced))` |
| `font-weight:700` | `.bold()` |
| `line-height:1.6` | `.lineHeight(.multiple(1.6))` |
| `letter-spacing` | `.letterSpacing(.em(0.02))` |
| `text-transform:uppercase` | `.textTransform(.uppercase)` |
| `text-align:center` | `.textAlign(.center)`. The values are `TextAlignment`: `.leading`, `.center`, `.trailing`, `.justified`. |
| `text-decoration:none` | `.textDecoration(.none)` |
| `white-space:nowrap; overflow:hidden; text-overflow:ellipsis` | `.lineLimit(1)`, or the three modifiers `.whiteSpace(.nowrap).overflow(.hidden).textOverflow(.ellipsis)` |
| `-webkit-line-clamp:2 …` | `.lineLimit(2)`. It emits all five declarations. |
| `min-height: 2lh` to keep cards level | `.lineLimit(2, reservesSpace: true)` or `.lineLimit(2...3)` |
| `border-radius:12px` | `.cornerRadius(.px(12))` |
| `border-radius:999px` (pill/circle) | `.clipShape(.capsule)` |
| `border:1px solid …` | `.border(width: .px(1), color: .border)` (style defaults to `.solid`) |
| `border-bottom:1px solid …` | `.border(.bottom, "1px solid var(--border)")` |
| `box-shadow:` | `.shadow("0 8px 24px rgba(0,0,0,.08)")` |
| `opacity:` | `.opacity(0.5)` |
| `transform:` / `transition:` | `.transform("translateY(-2px)")` / `.transition("transform 200ms ease")` |
| enter/leave animation | `.transition(enter: "card-in", exit: "card-out", durationMilliseconds: 240)` plus the two classes in the stylesheet |
| `backdrop-filter: blur(…)` | `.backdropFilter("blur(18px)")` |
| `overflow:auto` (scroll area) | `.overflow(.auto)` |
| `object-fit:cover` | `.objectFit(.cover)` (+ `.objectPosition("center")`) |
| `aspect-ratio:16/9` | `.aspectRatio(16, 9)` |
| `position:sticky; top:0` | `.position(.sticky).top(.zero)` |
| `position:fixed; inset:0` | `.position(.fixed).inset(.zero)` |
| `z-index` | `.zIndex(10)`. You only need it outside a `ZStack`. |
| `cursor:pointer` | Use a `Button` or `Link`, which get the right affordance. Otherwise `.cursor(.pointer)`. |
| `pointer-events:none` | `.pointerEvents(.none)` |
| `outline:none` | Don't remove focus rings without replacing them in the stylesheet (`:focus-visible`). `.outline(.none)` exists. |
| `scroll-margin-top` | `.scrollMarginTop(.px(84))` |
| `scrollbar-width:none` | `.scrollbarWidth(.none)` |
| `resize:vertical` | `.resize(.vertical)` |
| `:hover`, `:focus-visible`, `@media`, `@keyframes`, `--custom-property` values | Application stylesheet + `.class("name")`. There's no modifier for these, by design. |

## Layout

| Modifier | Signature / values |
|---|---|
| `padding` | `(_ value: Length)`, `(_ edges: Edge.Set, _ value: Length)`. Edges: `.top .leading .bottom .trailing .horizontal .vertical .all` |
| `margin` | Same shape as `padding` |
| `frame` | `(width: Length? = nil, height: Length? = nil, maxWidth: Length? = nil)` |
| `width`, `minWidth`, `maxWidth`, `height`, `minHeight`, `maxHeight` | `(_ value: Length)` |
| `display` | `DisplayValue`: `.block .inline .inlineBlock .flex .inlineFlex .grid .inlineGrid .none` |
| `alignItems` | `.start .end .flexStart .flexEnd .center .stretch .baseline` |
| `alignSelf` | `AlignSelfValue` |
| `justifyContent` | `.start .end .center .spaceBetween .spaceAround .spaceEvenly` |
| `flexWrap` | `FlexWrapValue` (`.wrap`, …) |
| `flexGrow`, `flexShrink` | `(_ value: Double)` |
| `flexBasis` | `(_ value: Length)` |
| `gap` | `(_ value: Length)`. Use it for a `Div` that is a flex or grid container. Stacks take `spacing:`. |
| `gridTemplateColumns` | `(_ value: String)` |
| `position` | `.static .relative .absolute .fixed .sticky` |
| `top`, `right`, `bottom`, `left` | `(_ value: Length)` |
| `inset` | `(_ value: Length)`, `(_ edges: Edge.Set, _ value: Length)` |
| `zIndex` | `(_ value: Int)` |
| `overflow` | `.visible .hidden .scroll .auto .clip` |
| `aspectRatio` | `(_ ratio: Double)`, `(_ width: Double, _ height: Double)`, `(_ value: AspectRatio)` |
| `objectFit` | `.cover .contain .fill .none .scaleDown` |
| `objectPosition` | `(_ value: ObjectPosition)`, `(_ cssValue: String)` |
| `overlay` / `background` (with content) | `(alignment: Alignment = .center, content: () -> some View)`. This builds a `ZStack`. |

`Alignment`: `.leading .center .trailing .top .bottom .topLeading .topTrailing
.bottomLeading .bottomTrailing`.

## Typography

| Modifier | Notes |
|---|---|
| `font(_ font: Font)` | Use the semantic tokens or `.system(size:weight:design:)`. Weight: `.ultraLight … .black`, `.weight(Int)`. Design: `.default .serif .rounded .monospaced` |
| `bold()` | |
| `foregroundStyle(_ color: Color)` | |
| `lineHeight(_ value: LineHeightValue)` | `.multiple(1.6)`, `.length(.px(24))`, `.percent(150)`, `.normal` |
| `letterSpacing(_ value: Length)` | |
| `textTransform(_:)` | `.uppercase .lowercase .capitalize` |
| `textAlign(_:)` | `.leading .center .trailing .justified` |
| `textDecoration(_:)` | `.none .underline .lineThrough .overline` |
| `whiteSpace(_:)` | `.normal .nowrap .pre .preWrap .preLine .breakSpaces` |
| `wordBreak(_:)` | `WordBreakValue` (`.breakWord`, …) |
| `textOverflow(_:)` | `.ellipsis`, … |
| `lineLimit` | `(Int?)`, `(Int, reservesSpace: Bool)`, `(ClosedRange<Int>)`, `(PartialRangeFrom<Int>)`, `(PartialRangeThrough<Int>)`. Don't follow it with `.display`/`.overflow`. |
| `Text.semanticRole(_:)` | Only on `Text`, so call it before other modifiers. `.span .p .h1 … .h6` |

## Surface

| Modifier | Notes |
|---|---|
| `background(_ color: Color)` | Lowers to `background-color` |
| `background(_ background: Background)` / `background(_ cssValue: String)` | For gradients and images |
| `cornerRadius(_ value: Length)` | |
| `clipShape(.capsule)` | |
| `border(width: Length, style: BorderLineStyle = .solid, color: Color)` | This is the preferred form. Styles: `.none .solid .dashed .dotted .double` |
| `border(_ border: Border)`, `border(_ cssValue: String)` | Escape hatch |
| `border(_ edges: Edge.Set, _ cssValue: String)` | Per edge; `.all` collapses to `border` |
| `shadow(_ cssValue: String)`, `shadow(_ shadow: BoxShadow)` | |
| `opacity(_ value: Double)` | |
| `transform(_:)`, `transition(_:)`, `backdropFilter(_:)` | Strings |
| `transition(enter:exit:durationMilliseconds:)` | Class names from the stylesheet. Browser runtime only. The duration has to match the CSS. |
| `buttonStyle(_ token: ButtonStyleToken)` | `.primary`, `.secondary`, or your own `ButtonStyleToken(className:declarations:)` |

## Interaction and focus

| Modifier | Notes |
|---|---|
| `cursor(_:)` | `.pointer .default .text .notAllowed .grab .grabbing` |
| `pointerEvents(_:)` | |
| `outline(_:)`, `resize(_:)`, `scrollMarginTop(_:)`, `scrollbarWidth(_:)` | |
| `defaultFocus()` | Focuses the element once it's inserted. Static output falls back to `autofocus`. |
| `onKeyDown(_ key: String, perform:)` | The DOM `KeyboardEvent.key` (`"Escape"`). Scoped to the element; a container needs `.attribute("tabindex", "-1")` + `.defaultFocus()`. Browser runtime only. |
| `onDrag { ItemProvider(object:) }`, `onDrop(of:isTargeted:perform:)`, `onDrop(of:delegate:)` | HTML drag and drop. Browser runtime only. |

## HTML-level hooks (use sparingly)

| Modifier | Use it for |
|---|---|
| `.class("name")` | A hook for a stylesheet rule (hover, media query, animation). Don't use it to re-implement a modifier. |
| `.id("name")` | The HTML `id` attribute: anchors, `label for=`. It is **not** SwiftUI's identity reset. |
| `.attribute(name, value)` | Valid HTML attributes with no dedicated modifier: `type`, `name`, `for`, `autocomplete`, `required`, `aria-*`, `tabindex`, `rel`, `target`. **Never `style`.** |

## Document

| Modifier | Notes |
|---|---|
| `navigationTitle(_ title: String)` | The browser tab title. It stays up to date in the runtime. |
| `navigationIcon(.svg("<svg…>"))`, `navigationIcon(.url("/icon.png"))` | The favicon. Application tooling has to copy the files. |
| `stylesheet(.external("x.css"))`, `stylesheet(.inline(css))` | A stylesheet that exists while this view is shown (for example a theme loaded with the data). Stylesheets for the whole app go on `Page`. |

## Composition, environment, lifecycle, localization

- `modifier(_ m: some ViewModifier)`. Write `struct X: ViewModifier { func body(content: Content) -> some View }`.
- `environment(object)`, `environment(Key.self, value)`
- `onAppear(perform:)`, `onDisappear(perform:)`, `task(priority:_:)`, `task(id:priority:_:)`, `onChange(of:initial:_:)` (two forms: `{ old, new in }` and `{ }`)
- `sheet(isPresented:content:)`
- `locale(_:)`, `localizationCatalog(_:)`, `localizationResolver(_:)`
- `Table` only: `.stickyHeader()`, `.rowBackground { row in Background? }`, `.listRowSpacing(_:)`, `.listRowCornerRadius(_:)`
- `TableRow` (in a table's `rows:` builder): `.font(_:)`, `.bold(_:)`, `.foregroundStyle(_:)` style the whole row.
- `Section` (in a table's `rows:` builder) styles its title row: `.listRowBackground(Background?)`, `.font(_:)`, `.bold(_:)`, `.foregroundStyle(_:)`, `.multilineTextAlignment(_:)`. Don't reach for `--swiftwebui-table-header-background` or a `.swiftwebui-table-section-header` rule to colour one section.

## Static-only client state

These modifiers serialize intent for the static renderer's generated JavaScript:
`setState(_:to:)`, `set(_ binding:to:)`, `bindText(_:)`, `bindAttribute(_:_:)`.
The browser runtime uses closures and `@State` instead. Don't mix them into
runtime apps.
