//
//  TableRow.swift
//  swift-web-ui
//
//  Created by Damian Van de Kauter on 18/12/2026.
//

import SwiftCSS

/// One row of a ``Table`` built with a `rows:` builder.
///
/// ```swift
/// Table(of: Line.self, id: { $0.id }) {
///     TableColumn("Article", value: { $0.article })
/// } rows: {
///     ForEach(lines) { line in
///         TableRow(line)
///             .bold(line.isFirstOfOrder)
///     }
/// }
/// ```
///
/// The row's value is handed to every column to build its cell, exactly as in a
/// table built from a collection. What a `TableRow` adds is styling of the row as
/// a whole: ``font(_:)``, ``bold(_:)`` and ``foregroundStyle(_:)`` land on the
/// `tr` element, so every cell in the row inherits them unless a cell sets its own.
public struct TableRow<Value> {
    let value: Value
    var modifiers: [ViewModifierNode] = []

    /// Creates a row showing `value`.
    public init(_ value: Value) {
        self.value = value
    }
}

public extension TableRow {
    /// Sets the font of every cell in the row.
    func font(_ font: Font?) -> TableRow {
        guard let font else { return self }
        return modified(.font(font))
    }

    /// Makes the text of every cell in the row bold, when `isActive` is true.
    func bold(_ isActive: Bool = true) -> TableRow {
        isActive ? modified(.fontWeight(.bold)) : self
    }

    /// Sets the text colour of every cell in the row.
    func foregroundStyle(_ color: SwiftCSS.Color) -> TableRow {
        modified(.foregroundStyle(color))
    }

    private func modified(_ modifier: ViewModifierNode) -> TableRow {
        var row = self
        row.modifiers.append(modifier)
        return row
    }
}
