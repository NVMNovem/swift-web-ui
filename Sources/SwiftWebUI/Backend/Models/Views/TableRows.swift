//
//  TableRows.swift
//  swift-web-ui
//
//  Created by Damian Van de Kauter on 18/12/2026.
//

/// The rows a ``TableRowBuilder`` collects: loose rows and ``Section``s of rows,
/// in the order they were declared.
///
/// You do not create this type yourself; it is what the `rows:` closure of a
/// ``Table``, a table ``Section`` or a table ``ForEach`` produces.
public struct TableRows<Row> {
    enum Entry {
        case row(TableRow<Row>)
        /// A titled group. `titleModifiers` style its title row: a background,
        /// a font, a colour, an alignment.
        case section(title: String, titleModifiers: [ViewModifierNode], rows: [TableRow<Row>])
    }

    let entries: [Entry]

    init(_ entries: [Entry]) {
        self.entries = entries
    }

    /// Every row, sections included, in declaration order.
    var allRows: [TableRow<Row>] {
        var rows: [TableRow<Row>] = []
        for entry in entries {
            switch entry {
            case .row(let row): rows.append(row)
            case .section(_, _, let sectionRows): rows += sectionRows
            }
        }
        return rows
    }

    /// The same rows with `modifier` added to the title row of every section.
    func addingSectionTitleModifier(_ modifier: ViewModifierNode) -> TableRows {
        var result: [Entry] = []
        for entry in entries {
            switch entry {
            case .row:
                result.append(entry)
            case .section(let title, let modifiers, let rows):
                result.append(.section(title: title, titleModifiers: modifiers + [modifier], rows: rows))
            }
        }
        return TableRows(result)
    }
}
