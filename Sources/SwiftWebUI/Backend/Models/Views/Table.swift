//
//  Table.swift
//  swift-web-ui
//
//  Created by Damian Van de Kauter on 16/09/2026.
//

import SwiftCSS

/// Rows of data shown as columns, with a default look and optional sorting.
///
/// ```swift
/// Table(products, id: { $0.id.uuidString }, sort: $sort) {
///     TableColumn("Name", value: { $0.name }) { product in
///         Text(product.name).font(.system(size: 13, weight: .medium))
///     }
///     TableColumn("Price", width: .px(96), alignment: .trailing, value: { $0.cents }) { product in
///         Text(product.formattedPrice)
///     }
///     TableColumn("On sale", width: .px(80)) { product in
///         Toggle(product)
///     }
/// }
/// .minWidth(.px(980))
/// ```
///
/// A table lowers to a real `table`/`thead`/`tbody` tree, so a screen reader
/// announces rows and columns and the sorted column, and it arrives already
/// wearing a plain default look. Everything that look decides is an ordinary
/// element declaration, so a modifier on the table overrides it: modifiers land on
/// the `table` element itself, which is where `minWidth`, `font`, `background` and
/// `border` mean what they look like they mean. Column width and alignment belong
/// to ``TableColumn``, and the generated class names —
/// `swiftwebui-table`, `swiftwebui-table-header`, `swiftwebui-table-header-cell`,
/// `swiftwebui-table-sort`, `swiftwebui-table-sort-indicator`,
/// `swiftwebui-table-row`, `swiftwebui-table-cell`, `swiftwebui-table-section`, and
/// `swiftwebui-table-section-header` — are there for the rules an
/// inline declaration cannot express, such as a hover state.
///
/// ### Sections and row styling
///
/// Declared with `rows:`, like SwiftUI's `Table(of:columns:rows:)`, a table
/// takes ``TableRow``s that style a whole row and ``Section``s that group rows
/// under a title row spanning every column. See `Table(of:id:sort:columns:rows:)`
/// and the Tables article.
///
/// ### Sorting
///
/// Sorting is state the application owns. Pass a ``TableSort`` binding and the
/// columns that declare a value or a comparator become header buttons: clicking one
/// sorts by it ascending, clicking the active one turns it round. The table reads
/// the binding while it lowers and orders the rows itself, so nothing else has to
/// keep a sorted copy.
///
/// Rows scroll horizontally the way any wide element does — put the table in a
/// container that scrolls, give it a `minWidth`, and use ``stickyHeader(_:)`` to keep
/// the header in view.
public struct Table<Data: Sequence>: View {
    public typealias Body = Never
    public typealias Row = Data.Element

    public let data: Data
    let identify: ((Row) -> ViewIdentityToken)?
    let columns: [TableColumn<Row>]
    let sort: Binding<TableSort?>?
    /// The rows of a table built with a `rows:` builder: rows, sections and
    /// per-row styling. `nil` for a table built from `data` alone.
    let rowContent: TableRows<Row>?
    var rowBackground: ((Row) -> Background?)?
    var showsHeader: Bool = true
    var headerIsSticky: Bool = false
    var columnLayout: TableColumnLayout?
    var rowSpacing: SwiftCSS.Length?
    var rowCornerRadius: SwiftCSS.Length?

    init(
        data: Data,
        identify: ((Row) -> ViewIdentityToken)?,
        columns: [TableColumn<Row>],
        sort: Binding<TableSort?>?,
        rowContent: TableRows<Row>? = nil
    ) {
        self.data = data
        self.identify = identify
        self.columns = columns
        self.sort = sort
        self.rowContent = rowContent
    }

    public var body: Never { fatalError("Table primitive body unavailable") }

    public func makeViewNode(in context: ViewContext) -> ViewNode {
        let activeSort = sort?.wrappedValue
        var sections: [TableNode.Section] = []
        var position = 0
        for group in rowGroups() {
            var rows: [TableNode.Row] = []
            for tableRow in ordered(group.rows, by: activeSort) {
                let row = tableRow.value
                let rowContext: ViewContext
                if let identify {
                    rowContext = context.appending(.identified(identify(row)))
                } else {
                    rowContext = context.child(position)
                }
                position += 1
                var cells: [ViewNode] = []
                for (column, cellIndex) in zip(columns, columns.indices) {
                    cells.append(column.content(row, rowContext.child(cellIndex)))
                }
                rows.append(.init(cells: cells, background: rowBackground?(row), modifiers: tableRow.modifiers))
            }
            sections.append(.init(title: group.title, titleModifiers: group.titleModifiers, rows: rows))
        }

        return .table(.init(
            columns: columns.map { column in
                .init(
                    id: column.id,
                    title: column.title,
                    width: column.width,
                    alignment: column.alignment,
                    sortOrder: activeSort?.columnID == column.id ? activeSort?.order : nil,
                    sortAction: sortAction(for: column, activeSort: activeSort)
                )
            },
            sections: sections,
            showsHeader: showsHeader,
            headerIsSticky: headerIsSticky,
            columnLayout: columnLayout ?? defaultColumnLayout,
            rowSpacing: rowSpacing,
            rowCornerRadius: rowCornerRadius
        ))
    }

    /// How the columns are sized when the table has not been told.
    ///
    /// Declaring a width on a column is a statement that the width matters, and a
    /// browser's own table layout treats it as a suggestion it may exceed — one
    /// long unwrapped line in one cell is enough to take a column far wider than
    /// it was given. So a table with any declared width holds its widths, and a
    /// table with none, having been told nothing, lets its content decide.
    private var defaultColumnLayout: TableColumnLayout {
        columns.contains { $0.width != nil } ? .fixed : .sizedToContent
    }

    /// The rows of one group in the order they are to be shown.
    ///
    /// Sorting happens here rather than in the caller so that a table is declared
    /// from the data as it is held, and so the header and the rows can never
    /// disagree about which column is the sorted one. Rows are sorted within their
    /// section; the sections keep the order they were declared in.
    private func ordered(_ rows: [TableRow<Row>], by activeSort: TableSort?) -> [TableRow<Row>] {
        guard let activeSort,
              let column = columns.first(where: { $0.id == activeSort.columnID }),
              let comparator = column.comparator
        else { return rows }
        let ascending = rows.sorted { comparator($0.value, $1.value) }
        return activeSort.order == .ascending ? ascending : Array(ascending.reversed())
    }

    /// One body group before it is sorted and lowered.
    private struct RowGroup {
        var title: String?
        var titleModifiers: [ViewModifierNode] = []
        var rows: [TableRow<Row>]
    }

    /// The body groups: one per ``Section``, and one per run of rows outside a
    /// section. A table built from `data` alone is one untitled group.
    private func rowGroups() -> [RowGroup] {
        guard let rowContent else {
            var rows: [TableRow<Row>] = []
            for row in data { rows.append(TableRow(row)) }
            return [RowGroup(title: nil, rows: rows)]
        }
        var groups: [RowGroup] = []
        var loose: [TableRow<Row>] = []
        for entry in rowContent.entries {
            switch entry {
            case .row(let row):
                loose.append(row)
            case .section(let title, let titleModifiers, let rows):
                if !loose.isEmpty {
                    groups.append(RowGroup(title: nil, rows: loose))
                    loose = []
                }
                groups.append(RowGroup(title: title, titleModifiers: titleModifiers, rows: rows))
            }
        }
        if !loose.isEmpty || groups.isEmpty { groups.append(RowGroup(title: nil, rows: loose)) }
        return groups
    }

    /// What clicking `column`'s header asks for.
    ///
    /// A first click sorts ascending; a click on the column already sorted by turns
    /// it round. A column with no comparator, or a table with no binding to write
    /// to, has no button at all rather than a dead one.
    private func sortAction(for column: TableColumn<Row>, activeSort: TableSort?) -> ActionIntent? {
        guard let sort, column.comparator != nil else { return nil }
        let next = TableSort(
            column.id,
            order: activeSort?.columnID == column.id ? activeSort!.order.reversed : .ascending
        )
        return .closure { sort.wrappedValue = next }
    }
}

// MARK: - Creating a table

public extension Table {
    /// Creates an unkeyed table.
    ///
    /// Rows are identified by position, so inserting or removing one shifts the
    /// state of every row after it. Prefer ``init(_:id:sort:columns:)`` when cells
    /// own state.
    init(
        _ data: Data,
        sort: Binding<TableSort?>? = nil,
        @TableColumnBuilder<Row> columns: () -> [TableColumn<Row>]
    ) {
        self.init(data: data, identify: nil, columns: columns(), sort: sort)
    }

    /// Creates an unkeyed table sorted through a non-optional binding.
    init(
        _ data: Data,
        sort: Binding<TableSort>,
        @TableColumnBuilder<Row> columns: () -> [TableColumn<Row>]
    ) {
        self.init(data: data, identify: nil, columns: columns(), sort: sort.optionalSort)
    }

    /// Creates a keyed table.
    ///
    /// Cell state follows its row through insertion, removal, and reordering — a
    /// sort included.
    init<ID: ViewIdentifiable>(
        _ data: Data,
        id: @escaping (Row) -> ID,
        sort: Binding<TableSort?>? = nil,
        @TableColumnBuilder<Row> columns: () -> [TableColumn<Row>]
    ) {
        self.init(data: data, identify: { id($0).viewIdentityToken }, columns: columns(), sort: sort)
    }

    /// Creates a keyed table sorted through a non-optional binding.
    init<ID: ViewIdentifiable>(
        _ data: Data,
        id: @escaping (Row) -> ID,
        sort: Binding<TableSort>,
        @TableColumnBuilder<Row> columns: () -> [TableColumn<Row>]
    ) {
        self.init(
            data: data,
            identify: { id($0).viewIdentityToken },
            columns: columns(),
            sort: sort.optionalSort
        )
    }
}

public extension Table {
    /// Creates a keyed table whose rows, sections and row styling are declared
    /// in a `rows:` builder, the way SwiftUI's `Table(of:columns:rows:)` does.
    ///
    /// ```swift
    /// Table(of: Line.self, id: { $0.id }) {
    ///     TableColumn("Article", value: { $0.article })
    ///     TableColumn("Length", alignment: .trailing, value: { $0.length })
    /// } rows: {
    ///     ForEach(groups) { group in
    ///         Section(group.title) {
    ///             ForEach(group.lines) { line in
    ///                 TableRow(line).bold(line.isFirstOfOrder)
    ///             }
    ///         }
    ///     }
    /// }
    /// ```
    ///
    /// Each ``Section`` becomes its own `tbody`, headed by a row whose one cell
    /// spans every column. When the table is sorted, rows are sorted within their
    /// section and the sections keep their order.
    init<Value, ID: ViewIdentifiable>(
        of rowType: Value.Type,
        id: @escaping (Value) -> ID,
        sort: Binding<TableSort?>? = nil,
        @TableColumnBuilder<Value> columns: () -> [TableColumn<Value>],
        @TableRowBuilder<Value> rows: () -> TableRows<Value>
    ) where Data == [Value] {
        let content = rows()
        var values: [Value] = []
        for row in content.allRows { values.append(row.value) }
        self.init(
            data: values,
            identify: { id($0).viewIdentityToken },
            columns: columns(),
            sort: sort,
            rowContent: content
        )
    }

    /// Creates a keyed table with a `rows:` builder, sorted through a
    /// non-optional binding.
    init<Value, ID: ViewIdentifiable>(
        of rowType: Value.Type,
        id: @escaping (Value) -> ID,
        sort: Binding<TableSort>,
        @TableColumnBuilder<Value> columns: () -> [TableColumn<Value>],
        @TableRowBuilder<Value> rows: () -> TableRows<Value>
    ) where Data == [Value] {
        self.init(of: rowType, id: id, sort: sort.optionalSort, columns: columns, rows: rows)
    }
}

public extension Table where Data.Element: Identifiable, Data.Element.ID: ViewIdentifiable {
    /// Creates a table keyed by each row's own identity.
    init(
        _ data: Data,
        sort: Binding<TableSort?>? = nil,
        @TableColumnBuilder<Row> columns: () -> [TableColumn<Row>]
    ) {
        self.init(data, id: { $0.id }, sort: sort, columns: columns)
    }

    /// Creates a table keyed by each row's own identity, sorted through a
    /// non-optional binding.
    init(
        _ data: Data,
        sort: Binding<TableSort>,
        @TableColumnBuilder<Row> columns: () -> [TableColumn<Row>]
    ) {
        self.init(data, id: { $0.id }, sort: sort.optionalSort, columns: columns)
    }
}

public extension Table {
    /// Creates a table keyed by each row's own identity, with a `rows:` builder.
    init<Value: Identifiable>(
        of rowType: Value.Type,
        sort: Binding<TableSort?>? = nil,
        @TableColumnBuilder<Value> columns: () -> [TableColumn<Value>],
        @TableRowBuilder<Value> rows: () -> TableRows<Value>
    ) where Data == [Value], Value.ID: ViewIdentifiable {
        self.init(of: rowType, id: { $0.id }, sort: sort, columns: columns, rows: rows)
    }

    /// Creates a table keyed by each row's own identity, with a `rows:` builder,
    /// sorted through a non-optional binding.
    init<Value: Identifiable>(
        of rowType: Value.Type,
        sort: Binding<TableSort>,
        @TableColumnBuilder<Value> columns: () -> [TableColumn<Value>],
        @TableRowBuilder<Value> rows: () -> TableRows<Value>
    ) where Data == [Value], Value.ID: ViewIdentifiable {
        self.init(of: rowType, id: { $0.id }, sort: sort.optionalSort, columns: columns, rows: rows)
    }
}

// MARK: - Table modifiers

public extension Table {
    /// Paints a row's background from the row itself.
    ///
    /// This is the one piece of row presentation a cell cannot express, because a
    /// cell only covers its own column. Returning `nil` leaves the row unpainted.
    func rowBackground(_ background: @escaping (Row) -> Background?) -> Table {
        var table = self
        table.rowBackground = background
        return table
    }

    /// Hides the header row.
    func headerHidden(_ hidden: Bool = true) -> Table {
        var table = self
        table.showsHeader = !hidden
        return table
    }

    /// Sizes the columns this way rather than the way the declared widths imply.
    ///
    /// Use ``TableColumnLayout/sizedToContent`` on a table whose columns declare
    /// widths but should still grow for their content, and
    /// ``TableColumnLayout/fixed`` on one that declares none but should share its
    /// width out evenly.
    func columnLayout(_ layout: TableColumnLayout) -> Table {
        var table = self
        table.columnLayout = layout
        return table
    }

    /// Puts this much vertical space between the body rows.
    ///
    /// The SwiftUI name for the same idea on a `List`. With
    /// ``rowBackground(_:)`` it lets rows read as separate cards: a painted row,
    /// a gap, the next painted row. The gap replaces the divider line between
    /// body cells, which would otherwise sit at the bottom of every card.
    ///
    /// The table's borders are kept apart rather than collapsed for this, and a
    /// browser spaces the outer edge of a separated table too, so the same space
    /// appears above the header and below the last row. Passing `nil`, the
    /// default, keeps rows joined by their divider.
    func listRowSpacing(_ spacing: SwiftCSS.Length?) -> Table {
        var table = self
        table.rowSpacing = spacing
        return table
    }

    /// Rounds the corners of every body row.
    ///
    /// SwiftUI has no counterpart; the name puts it beside
    /// ``listRowSpacing(_:)`` and ``rowBackground(_:)``, which it is meant to be
    /// used with. A table row cannot be rounded itself, so the first cell of
    /// each row takes the left corners and the last cell the right ones —
    /// a one-column row takes all four — and the row's background is painted
    /// on its cells so the rounding shows. Header cells stay square. Passing
    /// `nil`, the default, keeps square rows.
    func listRowCornerRadius(_ radius: SwiftCSS.Length?) -> Table {
        var table = self
        table.rowCornerRadius = radius
        return table
    }

    /// Keeps the header in place while the rows scroll under it.
    ///
    /// The header sticks to the top of the nearest scrolling ancestor, so this only
    /// shows when the table is inside one.
    func stickyHeader(_ enabled: Bool = true) -> Table {
        var table = self
        table.headerIsSticky = enabled
        return table
    }
}

private extension Binding where Value == TableSort {
    /// The same storage seen as optional, for the tables whose sort is never absent.
    ///
    /// A write of `nil` cannot reach it — nothing a table does produces one — so
    /// clearing the sort stays a thing only the application can do.
    var optionalSort: Binding<TableSort?> {
        Binding<TableSort?>(
            get: { wrappedValue },
            set: { newValue in
                guard let newValue else { return }
                wrappedValue = newValue
            },
            stateIdentity: stateIdentity
        )
    }
}
