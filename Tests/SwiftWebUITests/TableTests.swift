//
//  TableTests.swift
//  swift-web-ui
//
//  Created by Damian Van de Kauter on 16/09/2026.
//

import Testing
@_spi(Rendering) import SwiftWebUI
import SwiftWebUIStatic

private struct Product: Equatable {
    let id: String
    let name: String
    let cents: Int
}

private let products = [
    Product(id: "b", name: "Frikandel", cents: 320),
    Product(id: "a", name: "Bicky", cents: 480),
    Product(id: "c", name: "Curryworst", cents: 250),
]

private func sortBinding(_ storage: SortBox) -> Binding<TableSort?> {
    Binding(get: { storage.value }, set: { storage.value = $0 })
}

private final class SortBox {
    var value: TableSort?
    init(_ value: TableSort?) { self.value = value }
}

private func productTable(sort: Binding<TableSort?>? = nil) -> Table<[Product]> {
    Table(products, id: { $0.id }, sort: sort) {
        TableColumn("Name", value: { $0.name }) { product in
            Text(product.name)
        }
        TableColumn("Price", width: .px(96), alignment: .trailing, value: { $0.cents }) { product in
            Text("\(product.cents)")
        }
        TableColumn("Actions") { product in
            Button("Edit \(product.name)") {}
        }
    }
}

// MARK: - Structure

@Test func tableLowersToTableHeadAndBodyElements() {
    let table = requireTableElement(productTable())
    #expect(table?.tagName == "table")
    #expect(table?.attributes.contains { $0.name == "class" && $0.value == "swiftwebui-table" } == true)
    #expect(table?.styles.contains { $0.name == "border-collapse" && $0.value == "collapse" } == true)

    let sections = table?.children.compactMap { elementTagName($0) } ?? []
    #expect(sections == ["thead", "tbody"])

    let headerCells = children(of: firstChild(of: table?.children.first))
    #expect(headerCells.count == 3)
    #expect(headerCells.allSatisfy { $0.tagName == "th" })
    #expect(headerCells.allSatisfy { cell in cell.attributes.contains { $0.name == "scope" && $0.value == "col" } })

    let bodyRows = children(of: table?.children.last)
    #expect(bodyRows.count == 3)
    #expect(bodyRows.allSatisfy { $0.tagName == "tr" })
    #expect(children(of: bodyRows.first.map { WebNode.element($0) }).allSatisfy { $0.tagName == "td" })
}

@Test func tableColumnWidthAndAlignmentLandOnTheirOwnCells() {
    let table = requireTableElement(productTable())
    let headerCells = children(of: firstChild(of: table?.children.first))
    let priceHeader = headerCells[1]
    #expect(priceHeader.styles.contains { $0.name == "width" && $0.value == "96px" })
    #expect(priceHeader.styles.contains { $0.name == "text-align" && $0.value == "right" })

    let firstRowCells = children(of: table?.children.last.flatMap { firstChild(of: $0) })
    #expect(firstRowCells[1].styles.contains { $0.name == "text-align" && $0.value == "right" })
    #expect(firstRowCells[0].styles.contains { $0.name == "text-align" && $0.value == "left" })
}

@Test func tableModifiersOverrideTheDefaultLook() {
    let table = requireTableElement(ViewNodeToWebNodeLowerer().lower(
        productTable()
            .minWidth(.px(980))
            .width(.px(1200))
            .class("catalogue-table")
            .makeViewNode()
    ))
    #expect(table?.styles.contains { $0.name == "min-width" && $0.value == "980px" } == true)
    // The default `width: 100%` is declared first, so the modifier's value is the
    // one that survives normalization.
    #expect(table?.styles.filter { $0.name == "width" }.map { $0.value } == ["1200px"])
    #expect(table?.attributes.contains { $0.name == "class" && $0.value == "swiftwebui-table catalogue-table" } == true)
}

@Test func declaredColumnWidthsHoldAndAreOtherwiseLeftToTheContent() {
    // This table declares widths, so they are what the columns are.
    let declared = requireTableElement(productTable())
    #expect(declared?.styles.contains { $0.name == "table-layout" && $0.value == "fixed" } == true)

    // This one declares none, so nothing has been said about width.
    let undeclared = requireTableElement(
        Table(products, id: { $0.id }) {
            TableColumn("Name", value: { $0.name })
            TableColumn("Price", value: { $0.cents }) { Text("\($0.cents)") }
        }
    )
    #expect(undeclared?.styles.contains { $0.name == "table-layout" && $0.value == "auto" } == true)
}

@Test func columnLayoutOverridesWhatTheWidthsImply() {
    let sizedToContent = requireTableElement(productTable().columnLayout(.sizedToContent))
    #expect(sizedToContent?.styles.contains { $0.name == "table-layout" && $0.value == "auto" } == true)

    let fixed = requireTableElement(
        Table(products, id: { $0.id }) {
            TableColumn("Name", value: { $0.name })
        }
        .columnLayout(.fixed)
    )
    #expect(fixed?.styles.contains { $0.name == "table-layout" && $0.value == "fixed" } == true)
}

// MARK: - Sorting

@Test func sortableColumnsBecomeHeaderButtonsAndOthersStayText() {
    let box = SortBox(TableSort("Name"))
    let table = requireTableElement(productTable(sort: sortBinding(box)))
    let headerCells = children(of: firstChild(of: table?.children.first))

    let nameButton = children(of: headerCells.first.map { WebNode.element($0) }).first
    #expect(nameButton?.tagName == "button")
    #expect(nameButton?.attributes.contains { $0.name == "type" && $0.value == "button" } == true)
    #expect(headerCells[0].attributes.contains { $0.name == "aria-sort" && $0.value == "ascending" })

    // A browser styles its own form controls, so a header button says in as many
    // words that it wears whatever the header cell wears.
    let inherited = ["font", "color", "text-transform", "letter-spacing"]
    #expect(inherited.allSatisfy { name in
        nameButton?.styles.contains { $0.name == name && $0.value == "inherit" } == true
    })
    #expect(headerCells[1].attributes.contains { $0.name == "aria-sort" && $0.value == "none" })

    // A column with no comparator gets no control at all rather than a dead one.
    #expect(headerCells[2].attributes.allSatisfy { $0.name != "aria-sort" })
    #expect(children(of: headerCells[2]).isEmpty)
}

@Test func tableWithoutASortBindingHasNoHeaderButtons() {
    let table = requireTableElement(productTable())
    let headerCells = children(of: firstChild(of: table?.children.first))
    #expect(headerCells.allSatisfy { children(of: $0).isEmpty })
    #expect(headerCells.allSatisfy { cell in cell.attributes.allSatisfy { $0.name != "aria-sort" } })
}

@Test func tableOrdersItsRowsByTheActiveColumn() {
    let ascending = requireTableElement(productTable(sort: sortBinding(SortBox(TableSort("Name")))))
    #expect(rowTitles(ascending) == ["Bicky", "Curryworst", "Frikandel"])

    let descending = requireTableElement(
        productTable(sort: sortBinding(SortBox(TableSort("Name", order: .descending))))
    )
    #expect(rowTitles(descending) == ["Frikandel", "Curryworst", "Bicky"])

    // The column sorts on the amount behind the cell, not on the text in it.
    let byPrice = requireTableElement(productTable(sort: sortBinding(SortBox(TableSort("Price")))))
    #expect(rowTitles(byPrice) == ["Curryworst", "Frikandel", "Bicky"])

    // An unsorted table keeps the order it was handed.
    let unsorted = requireTableElement(productTable(sort: sortBinding(SortBox(nil))))
    #expect(rowTitles(unsorted) == ["Frikandel", "Bicky", "Curryworst"])
}

@Test func clickingAHeaderWritesTheNextSortThroughTheBinding() {
    let box = SortBox(TableSort("Name"))
    let table = requireTableElement(productTable(sort: sortBinding(box)))
    let headerCells = children(of: firstChild(of: table?.children.first))

    // The active column turns round.
    runAction(of: children(of: headerCells[0]).first)
    #expect(box.value == TableSort("Name", order: .descending))

    // Another column starts ascending, whichever way the previous one ran.
    runAction(of: children(of: headerCells[1]).first)
    #expect(box.value == TableSort("Price", order: .ascending))
}

@Test func theActiveColumnCarriesASortIndicator() {
    let ascending = requireTableElement(productTable(sort: sortBinding(SortBox(TableSort("Name")))))
    #expect(indicatorText(ascending, column: 0) == "\u{25B2}")
    #expect(indicatorText(ascending, column: 1) == nil)

    let descending = requireTableElement(
        productTable(sort: sortBinding(SortBox(TableSort("Name", order: .descending))))
    )
    #expect(indicatorText(descending, column: 0) == "\u{25BC}")
}

// MARK: - Row and header presentation

@Test func rowBackgroundPaintsTheRowItself() {
    let table = requireTableElement(
        productTable().rowBackground { $0.id == "a" ? Background("#eef") : nil }
    )
    let rows = children(of: table?.children.last)
    #expect(rows[1].styles.contains { $0.name == "background" && $0.value == "#eef" })
    #expect(rows[0].styles.isEmpty)
}

@Test func headerCanBeHiddenAndMadeSticky() {
    let hidden = requireTableElement(productTable().headerHidden())
    #expect(hidden?.children.compactMap { elementTagName($0) } == ["tbody"])

    let sticky = requireTableElement(productTable().stickyHeader())
    let headerCells = children(of: firstChild(of: sticky?.children.first))
    #expect(headerCells.allSatisfy { cell in
        cell.styles.contains { $0.name == "position" && $0.value == "sticky" }
            && cell.styles.contains { $0.name == "top" && $0.value == "0" }
    })
}

// MARK: - Row spacing and corners

private func hasStyle(_ element: WebElementNode?, _ name: String, _ value: String? = nil) -> Bool {
    element?.styles.contains { $0.name == name && (value == nil || $0.value == value) } == true
}

@Test func rowsStayJoinedByTheirDividerWithoutSpacingOrCorners() {
    let table = requireTableElement(productTable())
    #expect(hasStyle(table, "border-collapse", "collapse"))
    #expect(!hasStyle(table, "border-spacing"))
    let cells = children(of: children(of: table?.children.last)[0])
    #expect(cells.allSatisfy { hasStyle($0, "border-bottom") })
    #expect(cells.allSatisfy { !$0.styles.contains { $0.name.hasSuffix("-radius") } })
}

@Test func listRowSpacingSeparatesTheRowsAndDropsTheDivider() {
    let table = requireTableElement(productTable().listRowSpacing(.px(8)))
    #expect(hasStyle(table, "border-collapse", "separate"))
    #expect(hasStyle(table, "border-spacing", "0 8px"))
    #expect(!hasStyle(table, "border-collapse", "collapse"))

    let bodyCells = children(of: table?.children.last).flatMap { children(of: $0) }
    #expect(bodyCells.count == 9)
    #expect(bodyCells.allSatisfy { !hasStyle($0, "border-bottom") })
    // The header keeps its own rule under it.
    let headerCells = children(of: firstChild(of: table?.children.first))
    #expect(headerCells.allSatisfy { hasStyle($0, "border-bottom") })
}

@Test func listRowCornerRadiusRoundsTheOuterCellsOfEveryBodyRow() {
    let table = requireTableElement(
        productTable()
            .rowBackground { $0.id == "a" ? Background("#eef") : nil }
            .listRowCornerRadius(.px(5))
    )
    // Cells of a collapsed table cannot be rounded.
    #expect(hasStyle(table, "border-collapse", "separate"))
    #expect(hasStyle(table, "border-spacing", "0"))

    for row in children(of: table?.children.last) {
        let cells = children(of: row)
        #expect(hasStyle(cells[0], "border-top-left-radius", "5px"))
        #expect(hasStyle(cells[0], "border-bottom-left-radius", "5px"))
        #expect(!hasStyle(cells[0], "border-top-right-radius"))
        #expect(!cells[1].styles.contains { $0.name.hasSuffix("-radius") })
        #expect(hasStyle(cells[2], "border-top-right-radius", "5px"))
        #expect(hasStyle(cells[2], "border-bottom-right-radius", "5px"))
        #expect(!hasStyle(cells[2], "border-top-left-radius"))
    }

    // The painted row carries its background on its cells, where the rounding is.
    let painted = children(of: table?.children.last)[1]
    #expect(!hasStyle(painted, "background"))
    #expect(children(of: painted).allSatisfy { hasStyle($0, "background", "#eef") })

    let headerCells = children(of: firstChild(of: table?.children.first))
    #expect(headerCells.allSatisfy { !$0.styles.contains { $0.name.hasSuffix("-radius") } })
}

@Test func aOneColumnRowTakesAllFourCorners() {
    let table = requireTableElement(
        Table(products, id: { $0.id }) { TableColumn("Name", value: { $0.name }) }
            .listRowCornerRadius(.px(5))
    )
    let cell = children(of: children(of: table?.children.last)[0])[0]
    for corner in ["top-left", "top-right", "bottom-left", "bottom-right"] {
        #expect(hasStyle(cell, "border-\(corner)-radius", "5px"))
    }
}

@Test func rowSpacingAndCornersRenderInAStaticDocument() {
    let css = HTMLRenderer().renderView(
        Table([products[0]], id: { $0.id }) { TableColumn("Name", value: { $0.name }) }
            .rowBackground { _ in Background("#DBE8EB") }
            .listRowSpacing(.px(8))
            .listRowCornerRadius(.px(5))
    ).cssString()
    #expect(css.contains("border-collapse: separate"))
    #expect(css.contains("border-spacing: 0 8px"))
    #expect(css.contains("border-top-left-radius: 5px"))
    #expect(css.contains("border-bottom-right-radius: 5px"))
    #expect(css.contains("background: #DBE8EB"))
}

// MARK: - Sections and row styling

private struct Line: Identifiable, Equatable {
    let id: String
    let article: String
    let length: Int
    let isFirstOfOrder: Bool
}

private struct LineGroup {
    let title: String
    let lines: [Line]
}

private let lineGroups = [
    LineGroup(title: "Material EIK · 40 mm", lines: [
        Line(id: "1", article: "Plank", length: 2400, isFirstOfOrder: true),
        Line(id: "2", article: "Lat", length: 900, isFirstOfOrder: false),
    ]),
    LineGroup(title: "Material BEUK · 18 mm", lines: [
        Line(id: "3", article: "Paneel", length: 1200, isFirstOfOrder: true),
    ]),
]

private func lineTable(sort: Binding<TableSort?>? = nil) -> Table<[Line]> {
    Table(of: Line.self, sort: sort) {
        TableColumn("Article", value: { $0.article })
        TableColumn("Length", alignment: .trailing, value: { $0.length }) { line in
            Text("\(line.length)")
        }
    } rows: {
        ForEach(lineGroups) { group in
            Section(group.title) {
                ForEach(group.lines) { line in
                    TableRow(line).bold(line.isFirstOfOrder)
                }
            }
        }
    }
}

extension LineGroup: Identifiable { var id: String { title } }

@Test func eachSectionIsItsOwnBodyHeadedByARowSpanningEveryColumn() {
    let table = requireTableElement(lineTable())
    let sections = table?.children.compactMap { elementTagName($0) } ?? []
    #expect(sections == ["thead", "tbody", "tbody"])

    let bodies = Array(children(of: table!).dropFirst())
    #expect(bodies.allSatisfy { $0.attributes.contains { $0.name == "class" && $0.value == "swiftwebui-table-section" } })

    let firstBody = children(of: bodies[0])
    #expect(firstBody.count == 3)
    let headerCells = children(of: firstBody[0])
    #expect(headerCells.count == 1)
    #expect(headerCells[0].tagName == "th")
    #expect(headerCells[0].attributes.contains { $0.name == "colspan" && $0.value == "2" })
    #expect(headerCells[0].attributes.contains { $0.name == "scope" && $0.value == "rowgroup" })
    #expect(text(in: .element(headerCells[0])) == "Material EIK · 40 mm")
    #expect(children(of: bodies[1]).count == 2)
}

@Test func tableRowStylingLandsOnTheRow() {
    let table = requireTableElement(
        Table(of: Line.self) {
            TableColumn("Article", value: { $0.article })
        } rows: {
            TableRow(lineGroups[0].lines[0]).bold()
            TableRow(lineGroups[0].lines[1])
                .font(.system(size: 11))
                .foregroundStyle(.hex("#c00"))
        }
    )
    let rows = children(of: table?.children.last)
    #expect(rows.count == 2)
    #expect(rows[0].styles.contains { $0.name == "font-weight" && $0.value == "bold" })
    #expect(rows[1].styles.contains { $0.name == "color" && $0.value == "#c00" })
    #expect(rows[1].styles.contains { $0.name == "font-size" && $0.value == "11px" })
    #expect(!rows[1].styles.contains { $0.name == "font-weight" })
    // Rows outside a section stay in one plain body, as before.
    #expect(table?.children.last.flatMap { node -> [WebAttribute]? in
        guard case .element(let body) = node else { return nil }
        return body.attributes
    } == [])
}

@Test func rowsAreSortedWithinTheirSectionAndSectionsKeepTheirOrder() {
    let box = SortBox(TableSort("Length"))
    let table = requireTableElement(lineTable(sort: sortBinding(box)))
    let bodies = Array(children(of: table!).dropFirst())
    let firstArticles = children(of: bodies[0]).dropFirst().compactMap { row in
        children(of: row).first.flatMap { text(in: .element($0)) }
    }
    #expect(firstArticles == ["Lat", "Plank"])
    #expect(text(in: .element(children(of: children(of: bodies[1])[0])[0])) == "Material BEUK · 18 mm")
}

@Test func looseRowsAroundASectionGetTheirOwnBodies() {
    let lines = lineGroups[0].lines
    let table = requireTableElement(
        Table(of: Line.self) {
            TableColumn("Article", value: { $0.article })
        } rows: {
            TableRow(lines[0])
            Section("Rest") {
                for line in lines.dropFirst() { TableRow(line) }
            }
            if lines.count > 1 { TableRow(lines[1]) }
        }
    )
    let bodies = Array(children(of: table!).dropFirst())
    #expect(bodies.map { children(of: $0).count } == [1, 2, 1])
    #expect(bodies[0].attributes.isEmpty)
}

@Test func sectionHeadersFollowRowSpacingAndCorners() {
    let table = requireTableElement(lineTable().listRowSpacing(.px(8)).listRowCornerRadius(.px(5)))
    let header = children(of: children(of: children(of: table!)[1])[0])[0]
    #expect(!header.styles.contains { $0.name == "border-bottom" })
    for corner in ["top-left", "top-right", "bottom-left", "bottom-right"] {
        #expect(header.styles.contains { $0.name == "border-\(corner)-radius" && $0.value == "5px" })
    }

    let plain = requireTableElement(lineTable())
    let plainHeader = children(of: children(of: children(of: plain!)[1])[0])[0]
    #expect(plainHeader.styles.contains { $0.name == "border-bottom" })
    #expect(!plainHeader.styles.contains { $0.name.hasSuffix("-radius") })
}

@Test func anUnstyledSectionTitleKeepsTheDefaultLook() {
    let table = requireTableElement(lineTable())
    let header = children(of: children(of: children(of: table!)[1])[0])[0]
    #expect(header.styles == [
        .init(name: "padding", value: "0.5rem 0.75rem"),
        .init(name: "font-weight", value: "600"),
        .init(name: "text-align", value: "left"),
        .init(name: "background-color", value: "var(--swiftwebui-table-header-background, #f6f6f6)"),
        .init(name: "border-bottom", value: "1px solid var(--swiftwebui-table-border, #e0e0e0)"),
    ])
    #expect(header.attributes.map(\.name) == ["class", "colspan", "scope"])
}

private func styledSectionTable() -> Table<[Line]> {
    Table(of: Line.self) {
        TableColumn("Article", value: { $0.article })
        TableColumn("Length", value: { $0.length }) { Text("\($0.length)") }
    } rows: {
        Section("1 TEST ZAGEN") {
            ForEach(lineGroups[0].lines) { TableRow($0) }
        }
        .listRowBackground(Background(.hex("#365A87")))
        .foregroundStyle(.white)
        .font(.system(size: 13, weight: .semibold, design: .rounded))
        .multilineTextAlignment(.center)
        Section("2 PLAIN") {
            ForEach(lineGroups[1].lines) { TableRow($0) }
        }
    }
}

@Test func sectionTitleStylingLandsOnTheTitleCellAndReplacesItsDefaults() {
    let table = requireTableElement(styledSectionTable())
    let bodies = Array(children(of: table!).dropFirst())
    let header = children(of: children(of: bodies[0])[0])[0]
    let names = header.styles.map(\.name)
    for name in ["background-color", "color", "font-size", "font-weight", "font-family", "text-align"] {
        #expect(names.filter { $0 == name }.count == 1, "\(name) appears once")
    }
    #expect(header.styles.contains { $0.name == "background-color" && $0.value == "#365A87" })
    #expect(header.styles.contains { $0.name == "color" && $0.value == "white" })
    #expect(header.styles.contains { $0.name == "font-size" && $0.value == "13px" })
    #expect(header.styles.contains { $0.name == "font-weight" && $0.value == "600" })
    #expect(header.styles.contains { $0.name == "text-align" && $0.value == "center" })
    #expect(header.styles.contains { $0.name == "padding" })

    // Only the styled section changes; its rows and the next section do not.
    let plainHeader = children(of: children(of: bodies[1])[0])[0]
    #expect(plainHeader.styles.contains { $0.name == "background-color" && $0.value.hasPrefix("var(") })
    let firstRow = children(of: bodies[0])[1]
    #expect(firstRow.styles.isEmpty)
}

@Test func sectionTitleBoldAndGradientBackground() {
    let table = requireTableElement(
        Table(of: Line.self) {
            TableColumn("Article", value: { $0.article })
        } rows: {
            Section("Bold") { TableRow(lineGroups[0].lines[0]) }
                .bold()
                .listRowBackground("linear-gradient(#fff, #eee)")
            Section("Unchanged") { TableRow(lineGroups[0].lines[1]) }
                .bold(false)
                .listRowBackground(nil)
                .font(nil)
        }
    )
    let bodies = Array(children(of: table!).dropFirst())
    let bold = children(of: children(of: bodies[0])[0])[0]
    #expect(bold.styles.contains { $0.name == "font-weight" && $0.value == "bold" })
    #expect(bold.styles.contains { $0.name == "background" && $0.value == "linear-gradient(#fff, #eee)" })
    // The shorthand replaces the default colour rather than fighting it.
    #expect(!bold.styles.contains { $0.name == "background-color" })

    let unchanged = children(of: children(of: bodies[1])[0])[0]
    let plain = children(of: children(of: children(of: requireTableElement(lineTable())!)[1])[0])[0]
    #expect(unchanged.styles == plain.styles)
}

@Test func styledSectionTitleFollowsRowSpacingAndCorners() {
    let table = requireTableElement(styledSectionTable().listRowSpacing(.px(4)).listRowCornerRadius(.px(5)))
    let header = children(of: children(of: children(of: table!)[1])[0])[0]
    #expect(!header.styles.contains { $0.name == "border-bottom" })
    for corner in ["top-left", "top-right", "bottom-left", "bottom-right"] {
        #expect(header.styles.contains { $0.name == "border-\(corner)-radius" && $0.value == "5px" })
    }
    #expect(header.styles.contains { $0.name == "background-color" && $0.value == "#365A87" })
}

@Test func styledSectionTitleRendersInAStaticDocument() {
    let rendered = HTMLRenderer().renderView(styledSectionTable())
    let css = rendered.cssString()
    #expect(css.contains("background-color: #365A87"))
    #expect(css.contains("text-align: center"))
    #expect(rendered.content.htmlString().contains("1 TEST ZAGEN"))
}

@Test func sectionAndForEachStillWorkAsViews() {
    let node = ViewNodeToWebNodeLowerer().lower(
        Section {
            ForEach(["a", "b"], id: { $0 }) { Text($0) }
        }.makeViewNode()
    )
    guard case .element(let section) = node else {
        Issue.record("Expected a section element")
        return
    }
    #expect(section.tagName == "section")
    #expect(section.children.count == 2)
    #expect(text(in: node) == "a")
}

@Test func sectionedTableRendersInAStaticDocument() {
    let html = HTMLRenderer().renderView(lineTable()).content.htmlString()
    #expect(html.contains("colspan=\"2\""))
    #expect(html.contains("scope=\"rowgroup\""))
    #expect(html.contains("Material EIK · 40 mm"))
    #expect(html.split(separator: "<tbody").count == 3)
}

// MARK: - Static rendering

@Test func tableRendersAsMarkupAStaticDocumentCanServe() {
    let rendered = HTMLRenderer().renderView(
        Table([products[0]], id: { $0.id }) {
            TableColumn("Name", value: { $0.name })
        }
    )
    let html = rendered.content.htmlString()
    #expect(html.contains("<table"))
    #expect(html.contains("<th"))
    #expect(html.contains("scope=\"col\""))
    #expect(html.contains("Frikandel"))
}

/// The shape the hand-built product tables in applications actually have: a
/// leading control column, sortable text, an amount sorted on the number behind
/// it, a column of controls that sorts on nothing, a selected-row background, and
/// a header that stays put over a table wider than its container.
@Test func tableCoversAHandBuiltProductListing() {
    let box = SortBox(TableSort("price"))
    let selected: Set<String> = ["a"]

    let node = Table(products, id: { $0.id }, sort: sortBinding(box)) {
        TableColumn("", id: "selection", width: .px(18)) { product in
            Button(action: {}) { Text(selected.contains(product.id) ? "x" : "") }
        }
        TableColumn("Product", id: "name", value: { $0.name }) { product in
            VStack(alignment: .leading) {
                Text(product.name)
                Text(product.id)
            }
        }
        TableColumn("Price", id: "price", width: .px(96), alignment: .trailing, value: { $0.cents }) { product in
            Text("\(product.cents)")
        }
        TableColumn("On sale", id: "availability", width: .px(80)) { product in
            Button("Toggle \(product.name)") {}
        }
    }
    .rowBackground { selected.contains($0.id) ? Background("#eef") : nil }
    .stickyHeader()
    .minWidth(.px(980))
    .makeViewNode()

    let table = requireTableElement(ViewNodeToWebNodeLowerer().lower(node))
    #expect(table?.styles.contains { $0.name == "min-width" && $0.value == "980px" } == true)
    // The tick is in the selected row, which the price sort puts last.
    #expect(rowTitles(table) == ["", "", "x"])

    let headerCells = children(of: firstChild(of: table?.children.first))
    #expect(headerCells.count == 4)
    // Only the two columns with something to sort by are buttons.
    #expect(headerCells.map { children(of: $0).first?.tagName } == [nil, "button", "button", nil])
    #expect(headerCells[2].attributes.contains { $0.name == "aria-sort" && $0.value == "ascending" })

    // Sorted by the amount: the cheapest row is first, and it is not the selected one.
    let rows = children(of: table?.children.last)
    #expect(rows.first?.styles.isEmpty == true)
    #expect(rows.contains { $0.styles.contains { $0.name == "background" && $0.value == "#eef" } })
    #expect(secondCellTexts(table) == ["Curryworst", "Frikandel", "Bicky"])
}

// MARK: - Helpers

private func requireTableElement<Data: Sequence>(_ table: Table<Data>) -> WebElementNode? {
    requireTableElement(ViewNodeToWebNodeLowerer().lower(table.makeViewNode()))
}

private func requireTableElement(_ node: WebNode) -> WebElementNode? {
    guard case .element(let element) = node else {
        Issue.record("Expected a table element")
        return nil
    }
    return element
}

private func elementTagName(_ node: WebNode) -> String? {
    guard case .element(let element) = node else { return nil }
    return element.tagName
}

private func firstChild(of node: WebNode?) -> WebNode? {
    guard case .element(let element)? = node else { return nil }
    return element.children.first
}

private func children(of node: WebNode?) -> [WebElementNode] {
    guard case .element(let element)? = node else { return [] }
    return element.children.compactMap { child in
        guard case .element(let childElement) = child else { return nil }
        return childElement
    }
}

private func children(of element: WebElementNode) -> [WebElementNode] {
    children(of: WebNode.element(element))
}

/// The text of every first cell, which is the name column in these tables.
private func rowTitles(_ table: WebElementNode?) -> [String] {
    children(of: table?.children.last).compactMap { row in
        guard let cell = children(of: row).first else { return nil }
        return text(in: .element(cell))
    }
}

/// The text of every second cell, which is the name column in the listing table.
private func secondCellTexts(_ table: WebElementNode?) -> [String] {
    children(of: table?.children.last).compactMap { row in
        let cells = children(of: row)
        guard cells.count > 1 else { return nil }
        return text(in: .element(cells[1]))
    }
}

private func indicatorText(_ table: WebElementNode?, column: Int) -> String? {
    let headerCells = children(of: firstChild(of: table?.children.first))
    guard let button = children(of: headerCells[column]).first else { return nil }
    guard let indicator = children(of: button).first(where: { element in
        element.attributes.contains { $0.name == "class" && $0.value == "swiftwebui-table-sort-indicator" }
    }) else { return nil }
    return text(in: .element(indicator))
}

private func text(in node: WebNode) -> String? {
    switch node {
    case .text(let content): content
    case .element(let element): element.children.compactMap(text(in:)).first
    case .fragment(let children): children.compactMap(text(in:)).first
    case .keyed(_, let child): text(in: child)
    case .empty: nil
    }
}

private func runAction(of element: WebElementNode?) {
    guard case .closure(let action)? = element?.action else {
        Issue.record("Expected a closure action on the header button")
        return
    }
    action()
}
