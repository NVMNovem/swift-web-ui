# SwiftWebUI view reference

Source of truth: `Sources/SwiftWebUI/Backend/Models/Views/`. Only the views listed
here exist. There is no `List`, `ScrollView`, `NavigationStack`, `TextField`,
`Toggle`, `Picker`, `LazyVStack` or `AnyView`.

## Layout containers

```swift
VStack(alignment: .leading, spacing: .px(16)) { … }   // alignment: .center by default
HStack(alignment: .center, spacing: .px(8)) { … }
ZStack(alignment: .topTrailing) { … }                 // one grid cell; later children paint on top
Grid(spacing: .px(12)) { … }
Spacer()                                              // flex: 1 1 auto, aria-hidden
Group { … }                                           // transparent until modified; then a div
```

- Prefer stacks to `Div` + `.display(.flex)`. The stack's `alignment` already sets
  `align-items`.
- A builder takes up to 10 expressions. If you need more, nest them in a `Group` or
  a sub-stack.
- `if`, `if let`, `if`/`else` and `ForEach` work inside builders. `switch` with
  views of different types doesn't, so split it into `if`/`else` branches or
  subviews.

## Semantic containers

```swift
Article { … }    // <article>: a self-contained piece (a card, a post)
Section { … }    // <section>
Footer { … }     // <footer>
Form { … }       // <form>
Div { … }        // <div>: low-level escape hatch, not the default
Element("svg") { Element("circle").attribute("r", "32") }.attribute("viewBox", "0 0 80 80")
```

`Element(tag)` is for markup SwiftWebUI has no view for, mostly SVG. It is not a
way to emit HTML strings, and **never** a way to emit `<style>` or `<script>`.

## Text, links, images

```swift
Text("home.title")                       // literal → localization key
Text(user.name)                          // String value → shown as written
Text(verbatim: "© 2026 Novem")           // literal, not localized
Text("Intro", semanticRole: .p)          // or .semanticRole(.p), called before other modifiers

Link("nav.about", destination: "/about")
Link(destination: "/product/\(id)") { ProductCard(product: product) }

Image("assets/cover.jpg", alt: "Cover of the album")   // alt "" for decorative images
```

## Buttons

```swift
Button("cart.order") { order() }                  // literal → localized title
Button(product.name) { select(product) }          // String value → verbatim
Button(action: submit) {                          // rich label inside a real <button>
    HStack(spacing: .px(6)) {
        Image("send.svg", alt: "")
        Text("Send")
    }
}
.buttonStyle(.primary)                            // or .secondary, or your own ButtonStyleToken
```

- A label closure is built in a detached context, so `@State` declared *inside* it
  doesn't persist. Declare state on the enclosing view.
- To make something clickable, use `Button` or `Link`. Don't put `.cursor(.pointer)`
  on a `Div`.

A custom button style is a token, not a protocol:

```swift
import SwiftCSS

extension ButtonStyleToken {
    static let danger = ButtonStyleToken(
        className: "button danger",
        declarations: [
            BackgroundColor(Color("var(--danger)")).cssDeclaration,
            Color.white.cssDeclaration,
            BorderRadius(.px(8)).cssDeclaration,
            Padding("8px 14px").cssDeclaration,
        ]
    )
}
```

Hover and focus states for that class go in the application stylesheet
(`.button.danger:hover { … }`).

## Forms

```swift
Form {
    Label("Name").attribute("for", "name")
    Input()
        .id("name")
        .attribute("type", "text")
        .attribute("name", "name")
        .attribute("autocomplete", "name")
        .attribute("required", "")
        .defaultFocus()

    Label("Message").attribute("for", "message")
    TextArea().id("message").attribute("name", "message")

    Button("form.send").attribute("type", "submit")
}
.attribute("method", "post")
```

`Input()` and `TextArea()` take no arguments. There are no typed form attributes
yet, so `.attribute(_:_:)` is the intended API for them. `Label` takes a `String`,
which is shown **as written and not localized**, or a content closure. For a
translated label, use `Label { Text("form.name") }`.

## Collections

```swift
ForEach(items, id: { $0.sku }) { item in Row(item: item) }   // keyed (preferred)
ForEach(identifiableItems) { item in Row(item: item) }        // Identifiable → keyed
ForEach(staticLabels) { Text($0) }                            // unkeyed: positional identity
```

- `id:` is a closure, not a key path. The key type must be `ViewIdentifiable`.
  `String`, `Int`, and enums with a `String` or `Int` raw value conform.
- Key every list whose rows own state or can be inserted, removed or reordered.
  Use a domain identity, never the index.

## Table

```swift
@State private var sort = TableSort("Name")

Table(products, id: { $0.id }, sort: $sort) {
    TableColumn("Name", value: { $0.name })
    TableColumn("Price", width: .px(96), alignment: .trailing, value: { $0.cents }) { product in
        Text(product.formattedPrice)
    }
}
.stickyHeader()
.rowBackground { $0.isSoldOut ? Background(Color("var(--muted-bg)")) : nil }
```

The width and alignment of a column belong to `TableColumn`. Everything else is a
normal modifier on the table. The application owns the sorting, through the
binding.

Groups and per-row styling use SwiftUI's `rows:` form. Each `Section` is its own
`tbody` with a title row spanning every column; `TableRow` takes `font`, `bold`
and `foregroundStyle` for the whole row, and a `Section` takes
`listRowBackground`, `font`, `bold`, `foregroundStyle` and
`multilineTextAlignment` for its title row:

```swift
Table(of: Line.self, id: { $0.id }) {
    TableColumn("Article", value: { $0.article })
} rows: {
    ForEach(groups) { group in
        Section(group.title) {
            ForEach(group.lines) { line in TableRow(line).bold(line.isFirstOfOrder) }
        }
        .listRowBackground(Background(.hex("#365A87")))   // a coloured separator bar
        .foregroundStyle(.white)
    }
}
```

## Tabs

```swift
enum ProfileTab: String { case details, reviews }   // don't name it `Section`: that's a view
@State private var selection = ProfileTab.details

TabView(selection: $selection) {
    Tab("Details", value: .details) { DetailsView() }
    Tab("Reviews", value: .reviews) { ReviewsView() }
}
// TabBar(selection:) { Tab(…) } gives the bar without the panels.
```

## Dialogs and sheets

```swift
@State private var isEditing = false

Button("Edit") { isEditing = true }
    .sheet(isPresented: $isEditing) {
        EditForm(onDone: { isEditing = false })
    }

Dialog(isPresented: $isConfirming, isModal: true) { … }
```

A modal dialog uses the browser's top layer. You get a backdrop, a focus trap,
Escape-to-close, and the closed state is written back to the binding. Don't build
modals from `position: fixed` + `zIndex`. A modal dialog only works in the browser
runtime: a static render can only show a non-modal `<dialog open>`.

## Static-only views

`RemoteList(source:template:)` with `.loading {}`, `.empty {}` and `.error {}`
comes from `SwiftWebUIStatic` and runs on generated JavaScript. `Template(name) { … }`
belongs to it. Don't use them in a runtime app; use `.task` + `@State` there.
