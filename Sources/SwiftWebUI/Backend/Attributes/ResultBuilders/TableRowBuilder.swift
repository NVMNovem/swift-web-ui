//
//  TableRowBuilder.swift
//  swift-web-ui
//
//  Created by Damian Van de Kauter on 18/12/2026.
//

/// Collects the rows of a ``Table``: ``TableRow``s, ``Section``s of rows, and
/// ``ForEach`` loops over rows.
///
/// Like ``TableColumnBuilder``, this builds a concrete list rather than a view
/// tree: rows are values the table lowers itself.
@resultBuilder
public enum TableRowBuilder<Row> {
    public static func buildExpression(_ expression: TableRow<Row>) -> TableRows<Row> {
        TableRows([.row(expression)])
    }

    public static func buildExpression(_ expression: Section<TableRows<Row>>) -> TableRows<Row> {
        expression.content
    }

    public static func buildExpression<Data: Sequence>(_ expression: ForEach<Data, TableRows<Row>>) -> TableRows<Row> {
        var entries: [TableRows<Row>.Entry] = []
        for element in expression.data {
            entries += expression.content(element).entries
        }
        return TableRows(entries)
    }

    public static func buildExpression(_ expression: TableRows<Row>) -> TableRows<Row> { expression }
    public static func buildBlock() -> TableRows<Row> { TableRows([]) }

    public static func buildBlock(_ components: TableRows<Row>...) -> TableRows<Row> {
        var entries: [TableRows<Row>.Entry] = []
        for component in components { entries += component.entries }
        return TableRows(entries)
    }

    public static func buildOptional(_ component: TableRows<Row>?) -> TableRows<Row> { component ?? TableRows([]) }
    public static func buildEither(first component: TableRows<Row>) -> TableRows<Row> { component }
    public static func buildEither(second component: TableRows<Row>) -> TableRows<Row> { component }

    public static func buildArray(_ components: [TableRows<Row>]) -> TableRows<Row> {
        var entries: [TableRows<Row>.Entry] = []
        for component in components { entries += component.entries }
        return TableRows(entries)
    }
}
