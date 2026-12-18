//
//  Section.swift
//  swift-web-ui
//
//  Created by Damian Van de Kauter on 23/06/2026.
//

import SwiftCSS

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
///
/// The title row is styled with the modifiers SwiftUI uses for a list row and
/// its text — ``listRowBackground(_:)``, `font(_:)`, `bold(_:)`,
/// `foregroundStyle(_:)` and `multilineTextAlignment(_:)` — so a section can
/// read as a coloured separator bar:
///
/// ```swift
/// Section("1 TEST ZAGEN") { … }
///     .listRowBackground(Background(.hex("#365A87")))
///     .foregroundStyle(.white)
///     .font(.system(size: 13, weight: .semibold))
///     .multilineTextAlignment(.center)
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
        self.content = TableRows([.section(title: title, titleModifiers: [], rows: rows().allRows)])
    }
}

// MARK: - Styling a section's title row

public extension Section {
    /// Paints the section's title row.
    ///
    /// SwiftUI's modifier for a list row's background; on a table section it paints
    /// the row that holds the title, in place of the table's header background
    /// (`--swiftwebui-table-header-background`). The section's other rows keep
    /// their own background. Passing `nil` keeps the default.
    func listRowBackground<Row>(_ background: Background?) -> Section where Content == TableRows<Row> {
        guard let background else { return self }
        return titleModified(.background(background))
    }

    /// Sets the font of the section's title.
    ///
    /// A font with a weight replaces the title's default semibold weight.
    func font<Row>(_ font: Font?) -> Section where Content == TableRows<Row> {
        guard let font else { return self }
        return titleModified(.font(font))
    }

    /// Makes the section's title bold, when `isActive` is true.
    func bold<Row>(_ isActive: Bool = true) -> Section where Content == TableRows<Row> {
        isActive ? titleModified(.fontWeight(.bold)) : self
    }

    /// Sets the colour of the section's title.
    func foregroundStyle<Row>(_ color: SwiftCSS.Color) -> Section where Content == TableRows<Row> {
        titleModified(.foregroundStyle(color))
    }

    /// Aligns the section's title within its row.
    ///
    /// SwiftUI's name for the alignment of text; it lowers to `text-align` on the
    /// title cell, which starts out leading.
    func multilineTextAlignment<Row>(_ alignment: TextAlignment) -> Section where Content == TableRows<Row> {
        titleModified(.textAlign(alignment))
    }

    private func titleModified<Row>(_ modifier: ViewModifierNode) -> Section where Content == TableRows<Row> {
        Section(content: content.addingSectionTitleModifier(modifier))
    }
}
