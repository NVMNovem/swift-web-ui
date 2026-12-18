# Tables

Show rows of data as columns, with a default look and application-owned sorting.

## Overview

``Table`` takes the rows as they are held and a description of the columns. It
lowers to a real `table`, `thead`, and `tbody` tree, so rows and columns are
announced as such and the sorted column is announced with them.

```swift
Table(products, id: { $0.id.uuidString }) {
    TableColumn("Name", value: { $0.name })
    TableColumn("Price", width: .px(96), alignment: .trailing) { product in
        Text(product.formattedPrice)
    }
}
```

A column either shows plain text it also sorts by, or builds whatever view its
cell needs — an editable field, a switch, a button opening an inspector.

## Sorting

Sorting is state the application owns: pass a ``TableSort`` binding, and every
column that declares something to sort by becomes a header button. Clicking one
sorts by it ascending; clicking the column already sorted by turns it round. The
table reads the binding while it lowers and orders the rows itself, so nothing
else has to keep a sorted copy.

```swift
struct ProductsTable: View {
    @State private var sort = TableSort("Name")
    let products: [Product]

    var body: some View {
        Table(products, id: { $0.id.uuidString }, sort: $sort) {
            TableColumn("Name", value: { $0.name })

            // Sorted on the amount behind the cell, not the text in it.
            TableColumn("Price", width: .px(96), alignment: .trailing, value: { $0.cents }) { product in
                Text(product.formattedPrice)
            }

            // An order no single value expresses: missing sorts last.
            TableColumn("Section", width: .px(160), sortBy: { ($0.section ?? "\u{FFFF}") < ($1.section ?? "\u{FFFF}") }) { product in
                Text(product.section ?? "—")
            }

            // Nothing to sort by, so no button: a column of controls.
            TableColumn("On sale", width: .px(80)) { product in
                Switch(isOn: product.isAvailable) { isOn in store.setAvailable(product, isOn) }
            }
        }
    }
}
```

The sort is an ordinary value, so it can be persisted, restored, or set from
elsewhere — a saved view, a deep link, a "sort by price" button beside the table.
A table given no binding sorts nothing and shows no header buttons; the rows
appear in the order they were handed over.

When a sort lives outside `@State` — in a store, say — wrap it in a binding that
also asks for the redraw that store would normally ask for:

```swift
Table(rows, id: { $0.id }, sort: Binding(
    get: { store.sort },
    set: { store.sort = $0; Redraw.request() }
)) { ... }
```

Column identifiers have to be unique within one table: a ``TableSort`` names a
column, and two columns answering to the same name make the sort ambiguous. The
default identifier is the column title, so only same-titled columns need an
explicit `id:`.

A statically rendered document has nothing to run a header button, so it shows the
rows in the order they were handed over, sorted or not. Sorting is a runtime
feature, like every other closure action.

## Customizing the look

A table arrives wearing a plain default look, and every part of it is an ordinary
element declaration rather than a stylesheet rule, so an application modifier
overrides it. Modifiers land on the `table` element itself:

```swift
Div {
    Table(rows, id: { $0.id }, sort: $sort) { ... }
        .stickyHeader()
        .minWidth(.px(1080))
        .font(.system(size: 13))
        .rowBackground { selection.contains($0.id) ? Background(Color("var(--accent-soft)")) : nil }
}
.overflow(.auto)
```

- Column width and alignment belong to ``TableColumn``, because they describe one
  column rather than the table. A table that declares any width holds every
  declared width and shares what is left among the columns with none; a table that
  declares no width at all lets each column size to its own content.
  ``Table/columnLayout(_:)`` overrides that choice either way.

  The difference is worth knowing, because a browser's own table layout treats a
  width as a suggestion: one cell of text that does not wrap can take a column far
  wider than it was given and squeeze the columns beside it out of the way. Holding
  the widths is also what lets a cell be cut off — an ellipsis needs a width to be
  cut against.
- ``Table/rowBackground(_:)`` paints a row from the row itself. It is the one piece
  of row presentation a cell cannot express, since a cell only covers its column.
- ``Table/listRowSpacing(_:)`` puts vertical space between body rows, and
  ``Table/listRowCornerRadius(_:)`` rounds them. With a row background they make
  each row a card of its own — see "Rows as cards" below.
- ``Table/stickyHeader(_:)`` keeps the header in place while rows scroll under it.
  It sticks to the nearest scrolling ancestor, so the table needs to be inside one.
- ``Table/headerHidden(_:)`` drops the header row.
- Horizontal scrolling is ordinary layout: a `minWidth` on the table and a
  container that scrolls. Mind what is between the two. A panel that is exactly
  as wide as the screen gives it — `width: 100%` with its overflow hidden or
  clipped, which is what a rounded surface usually is — cuts the table off at its
  own edge, and the scrolling container outside it has nothing wider than itself
  to scroll, so the columns past that edge cannot be reached at all. Let such a
  panel be sized by its content as well (`min-width: min-content`) so it overflows
  the scroller rather than swallowing the overflow.

### Rows as cards

```swift
Table(lines, id: { $0.id }) { ... }
    .rowBackground { line in Background(line.isOdd ? "#DBE8EB" : "#DAEDCC") }
    .listRowSpacing(.px(8))
    .listRowCornerRadius(.px(5))
```

``Table/listRowSpacing(_:)`` is SwiftUI's name for the same idea on a `List`.
The rows are spaced by keeping the table's borders separate
(`border-collapse: separate; border-spacing: 0 8px`), and the gap replaces the
divider line under each body cell. A browser spaces the table's outer edge the
same way, so the gap also appears above the header and below the last row.

A table row cannot be rounded, so ``Table/listRowCornerRadius(_:)`` rounds the
first cell's left corners and the last cell's right ones — all four on a
one-column table — and paints the row background on the cells, where the rounding
shows. Header cells stay square. A browser ignores the radius on the cells of a
collapsed table, so rounding keeps the borders separate too, with no spacing
unless a row spacing asks for it.

Two colours are read from custom properties, so a theme can set them once
instead of restyling every cell: `--swiftwebui-table-border` and
`--swiftwebui-table-header-background`.

For the rules an inline declaration cannot express — a hover state, a striped row,
a print variant — the generated markup carries named classes:
`swiftwebui-table`, `swiftwebui-table-header`, `swiftwebui-table-header-cell`,
`swiftwebui-table-sort`, `swiftwebui-table-sort-indicator`,
`swiftwebui-table-row`, `swiftwebui-table-cell`, `swiftwebui-table-section`, and
`swiftwebui-table-section-header`. Those rules belong to the
application stylesheet; SwiftWebUI declares none of them itself.

## Sections and row styling

A table can also be declared row by row, the way SwiftUI's
`Table(of:columns:rows:)` does. The `rows:` builder takes ``TableRow``s,
``ForEach`` loops and plain `for` loops over them, and ``Section``s:

```swift
Table(of: Line.self, id: { $0.id }) {
    TableColumn("Article", value: { $0.article })
    TableColumn("Length", alignment: .trailing, value: { $0.length }) { line in
        Text("\(line.length) mm")
    }
} rows: {
    ForEach(groups) { group in
        Section(group.title) {                 // "Material EIK · 40 mm"
            ForEach(group.lines) { line in
                TableRow(line).bold(line.isFirstOfOrder)
            }
        }
    }
}
```

- Each ``Section`` becomes its own `tbody`, with the class
  `swiftwebui-table-section`, headed by a row whose single `th` spans every
  column (`colspan`, `scope="rowgroup"`) and carries the class
  `swiftwebui-table-section-header`. The table keeps a single `thead`, which a
  browser repeats at the top of every printed page, and a print stylesheet can
  break pages between `tbody` elements. Rows outside any section are kept together
  in a plain `tbody` of their own.
- ``TableRow/font(_:)``, ``TableRow/bold(_:)`` and
  ``TableRow/foregroundStyle(_:)`` style the `tr`, so every cell in the row
  inherits them. A cell that sets its own font or colour still wins.
- The title row is styled on the ``Section``, with the modifiers SwiftUI uses
  for a list row and its text: ``Section/listRowBackground(_:)`` paints it in
  place of the header background, and ``Section/font(_:)``, ``Section/bold(_:)``,
  ``Section/foregroundStyle(_:)`` and ``Section/multilineTextAlignment(_:)``
  set its text. They land on the title cell and replace the defaults they set —
  a font with a weight replaces the semibold, an alignment the leading one. See
  <doc:Tables#Sections-as-separator-bars>.
- A sorted table sorts the rows within each section. The sections keep the order
  they were declared in.
- ``Table/rowBackground(_:)``, ``Table/listRowSpacing(_:)`` and
  ``Table/listRowCornerRadius(_:)`` apply to these rows as to any other. A section
  header follows the spacing (no divider line under it) and the corner radius (all
  four corners).
- Rows take their identity from the table's `id:`, or from rows that are
  `Identifiable`, so a ``ForEach`` in `rows:` needs no `id:` of its own. A
  ``Section`` inside a section is not nested: its rows join the outer section.

### Sections as separator bars

Styled, a section's title row reads as a coloured bar between groups:

```swift
Table(of: Line.self, id: { $0.id }) {
    TableColumn("Article", value: { $0.article })
    TableColumn("Length", alignment: .trailing, value: { $0.length })
} rows: {
    ForEach(groups) { group in
        Section(group.title) {                 // "1 TEST ZAGEN"
            ForEach(group.lines) { TableRow($0) }
        }
        .listRowBackground(Background(.hex("#365A87")))
        .foregroundStyle(.white)
        .font(.system(size: 13, weight: .semibold, design: .rounded))
        .multilineTextAlignment(.center)
    }
}
.listRowSpacing(.px(4))
.listRowCornerRadius(.px(5))   // the title row is rounded too
```

The styling applies to the title row only; the section's rows keep their own
look and take ``TableRow`` modifiers as before. A section left unstyled looks as
it always has.

## Row identity

Give the table an `id:` — or rows that are `Identifiable` — when cells own state.
Cell state then follows its row through insertion, removal, and reordering, a
sort included. An unkeyed table identifies rows by position, so a sort moves
state between rows.

## Topics

### Tables

- ``Table``
- ``TableColumn``
- ``TableColumnBuilder``
- ``TableRow``
- ``TableRows``
- ``TableRowBuilder``
- ``Section``
- ``TableSort``
- ``TableSortOrder``
- ``TableColumnLayout``
