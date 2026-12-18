//
//  Section.swift
//  swift-web-ui
//
//  Created by Damian Van de Kauter on 23/06/2026.
//

/// A group of content: a `section` element in a view, or a titled group of rows
/// in a ``Table``.
///
/// In a table's `rows:` builder a section becomes its own `tbody`, headed by a row
/// whose one cell spans every column:
///
/// ```swift
/// Section("Material EIK · 40 mm") {
///     ForEach(oakLines) { TableRow($0) }
/// }
/// ```
public struct Section<Content> {
    public let content: Content
}

extension Section: View where Content: View {
    public typealias Body = Never

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: Never { fatalError("Section primitive body unavailable") }

    public func makeViewNode(in context: ViewContext) -> ViewNode {
        .container(.init(kind: .section, children: content.makeViewNode(in: context.content).groupChildren))
    }
}

public extension Section {
    /// A titled group of table rows.
    ///
    /// The title is shown in a header row spanning every column, and the rows are
    /// sorted within the section when the table is sorted. A section inside a
    /// section is not nested: its rows join the outer section.
    init<Row>(
        _ title: String,
        @TableRowBuilder<Row> rows: () -> TableRows<Row>
    ) where Content == TableRows<Row> {
        self.content = TableRows([.section(title: title, rows: rows().allRows)])
    }
}
