//
//  TableNode.swift
//  swift-web-ui
//
//  Created by Damian Van de Kauter on 16/09/2026.
//

import SwiftCSS

/// A tabular grid of already-lowered cells.
///
/// Rows arrive in the order they are to be shown: ``Table`` applies the active
/// sort while it lowers, so the node carries a decided list rather than a
/// comparator the renderers would have to run. What remains renderer-neutral is
/// the *presentation* of the sort — which column is active, which way it runs,
/// and what clicking a header asks for.
public struct TableNode {
    /// One column's header, and how its cells are laid out.
    public struct Column {
        public let id: String
        public let title: String
        public let width: SwiftCSS.Length?
        public let alignment: TextAlignment
        /// Which way this column runs, when it is the one being sorted by.
        public let sortOrder: TableSortOrder?
        /// What clicking this header asks for, when the column can be sorted at all.
        public let sortAction: ActionIntent?

        public init(
            id: String,
            title: String,
            width: SwiftCSS.Length?,
            alignment: TextAlignment,
            sortOrder: TableSortOrder?,
            sortAction: ActionIntent?
        ) {
            self.id = id
            self.title = title
            self.width = width
            self.alignment = alignment
            self.sortOrder = sortOrder
            self.sortAction = sortAction
        }
    }

    /// One row's cells, in column order.
    public struct Row {
        public let cells: [ViewNode]
        public let background: Background?
        /// Styling of the row as a whole — a font, a weight, a colour — that every
        /// cell inherits.
        public let modifiers: [ViewModifierNode]

        public init(cells: [ViewNode], background: Background?, modifiers: [ViewModifierNode] = []) {
            self.cells = cells
            self.background = background
            self.modifiers = modifiers
        }
    }

    /// A run of rows that is lowered as one `tbody`, optionally headed by a title
    /// row spanning every column.
    public struct Section {
        public let title: String?
        /// Styling of the title row — a background, a font, a colour, an
        /// alignment — applied to its one cell over the defaults.
        public let titleModifiers: [ViewModifierNode]
        public let rows: [Row]

        public init(title: String?, titleModifiers: [ViewModifierNode] = [], rows: [Row]) {
            self.title = title
            self.titleModifiers = titleModifiers
            self.rows = rows
        }
    }

    public let columns: [Column]
    /// The body sections, in order. A table without sections has one, untitled.
    public let sections: [Section]
    /// Every body row, in order, across sections.
    public var rows: [Row] {
        var rows: [Row] = []
        for section in sections { rows += section.rows }
        return rows
    }
    public let showsHeader: Bool
    /// Whether the header stays put while the rows scroll under it.
    public let headerIsSticky: Bool
    /// How the columns are sized.
    public let columnLayout: TableColumnLayout
    /// The vertical space between body rows, when they stand apart.
    public let rowSpacing: SwiftCSS.Length?
    /// The corner radius of every body row, when rows are rounded.
    public let rowCornerRadius: SwiftCSS.Length?

    public init(
        columns: [Column],
        rows: [Row],
        showsHeader: Bool,
        headerIsSticky: Bool,
        columnLayout: TableColumnLayout,
        rowSpacing: SwiftCSS.Length? = nil,
        rowCornerRadius: SwiftCSS.Length? = nil
    ) {
        self.init(
            columns: columns,
            sections: [.init(title: nil, rows: rows)],
            showsHeader: showsHeader,
            headerIsSticky: headerIsSticky,
            columnLayout: columnLayout,
            rowSpacing: rowSpacing,
            rowCornerRadius: rowCornerRadius
        )
    }

    public init(
        columns: [Column],
        sections: [Section],
        showsHeader: Bool,
        headerIsSticky: Bool,
        columnLayout: TableColumnLayout,
        rowSpacing: SwiftCSS.Length? = nil,
        rowCornerRadius: SwiftCSS.Length? = nil
    ) {
        self.columns = columns
        self.sections = sections
        self.showsHeader = showsHeader
        self.headerIsSticky = headerIsSticky
        self.columnLayout = columnLayout
        self.rowSpacing = rowSpacing
        self.rowCornerRadius = rowCornerRadius
    }
}
