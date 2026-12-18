//
//  ViewNodeToWebNodeLowerer.swift
//  swift-web-ui
//
//  Created by Damian Van de Kauter on 20/07/2026.
//

import SwiftCSS

/// The single semantic lowering boundary shared by static and runtime renderers.
@_spi(Rendering)
public struct ViewNodeToWebNodeLowerer {
    public init() {}

    public func lower(_ node: ViewNode) -> WebNode {
        lowerView(node).webNode
    }

    /// Lowers body presentation and document-level metadata in one semantic pass.
    public func lowerView(_ node: ViewNode) -> LoweredView {
        var metadata = ViewDocumentMetadata()
        let webNode = lower(node, modifiers: [], metadata: &metadata)
        return LoweredView(webNode: webNode, documentMetadata: metadata)
    }

    private func lower(
        _ node: ViewNode,
        modifiers: [ViewModifierNode],
        metadata: inout ViewDocumentMetadata
    ) -> WebNode {
        let navigationTitle = modifiers.compactMap { modifier -> String? in
            if case .navigationTitle(let title) = modifier { return title }
            return nil
        }.last
        let navigationIcon = modifiers.compactMap { modifier -> NavigationIcon? in
            if case .navigationIcon(let icon) = modifier { return icon }
            return nil
        }.last
        // Stylesheets collect once per view, where its modifier chain reaches the
        // view itself and `modifiers` holds the whole chain in declaration order.
        // That happens before the children lower, so an ancestor's come first and
        // a descendant's can override them.
        if !node.carriesModifiersInward {
            for modifier in modifiers {
                if case .stylesheet(let stylesheet) = modifier {
                    metadata.stylesheets.append(stylesheet)
                }
            }
        }
        defer {
            // Children lower first. Metadata on their containing view therefore
            // overrides descendant metadata, while the last sibling wins when a
            // container itself has none.
            if let navigationTitle { metadata.navigationTitle = navigationTitle }
            if let navigationIcon { metadata.navigationIcon = navigationIcon }
        }

        switch node {
        case .empty:
            return .empty
        case .text(let text):
            return element(
                tagName: tagName(for: text.semanticRole),
                modifiers: modifiers,
                children: [.text(text.content)]
            )
        case .container(let container):
            return lower(container, modifiers: modifiers, metadata: &metadata)
        case .button(let button):
            return element(
                tagName: "button",
                modifiers: modifiers,
                children: plainTextOrLowered(button.label, metadata: &metadata),
                action: button.action
            )
        case .link(let link):
            return element(
                tagName: "a",
                baseAttributes: [.init(name: "href", value: link.destination)],
                modifiers: modifiers,
                children: link.usesPlainTextLabel
                    ? plainTextOrLowered(link.label, metadata: &metadata)
                    : flattenedChildren(of: lower(link.label, modifiers: [], metadata: &metadata))
            )
        case .image(let image):
            return element(
                tagName: "img",
                baseAttributes: [
                    .init(name: "src", value: image.source),
                    .init(name: "alt", value: image.alternativeText),
                ],
                modifiers: modifiers
            )
        case .input:
            return element(tagName: "input", modifiers: modifiers)
        case .textArea:
            return element(tagName: "textarea", modifiers: modifiers)
        case .spacer:
            return element(
                tagName: "div",
                baseAttributes: [.init(name: "aria-hidden", value: "true")],
                baseStyles: [.init(name: "flex", value: "1 1 auto")],
                modifiers: modifiers
            )
        case .tabControl(let control):
            return lower(control, modifiers: modifiers, metadata: &metadata)
        case .table(let table):
            return lower(table, modifiers: modifiers, metadata: &metadata)
        case .group(let children):
            return lowerGroup(children, modifiers: modifiers, metadata: &metadata)
        case .modified(let modified):
            return lower(
                modified.content,
                modifiers: modified.modifiers + modifiers,
                metadata: &metadata
            )
        case .keyed(let token, let content):
            return .keyed(token.webKey, lower(content, modifiers: modifiers, metadata: &metadata))
        }
    }

    private func lower(
        _ container: ContainerNode,
        modifiers: [ViewModifierNode],
        metadata: inout ViewDocumentMetadata
    ) -> WebNode {
        if case .group = container.kind {
            return lowerGroup(container.children, modifiers: modifiers, metadata: &metadata)
        }

        let tagName: String
        var attributes: [WebAttribute] = []
        var styles: [WebStyleDeclaration] = []
        var children: [WebNode] = []
        var sharesOneGridCell = false
        var presentation: DialogPresentation?
        var dismissAction: ActionIntent?

        switch container.kind {
        case .group:
            return lowerGroup(container.children, modifiers: modifiers, metadata: &metadata)
        case .vertical(let alignment, let spacing):
            tagName = "div"
            styles = stackStyles(direction: "column", alignment: alignment, spacing: spacing)
        case .horizontal(let alignment, let spacing):
            tagName = "div"
            styles = stackStyles(direction: "row", alignment: alignment, spacing: spacing)
        case .grid(let spacing):
            tagName = "div"
            styles = [style(Display(.grid).cssDeclaration)]
            if let spacing { styles.append(style(Gap(spacing).cssDeclaration)) }
        case .layered(let alignment):
            tagName = "div"
            styles = layeredStyles(alignment: alignment)
            sharesOneGridCell = true
        case .dialog(let dialogPresentation, let onDismiss):
            tagName = "dialog"
            presentation = dialogPresentation
            dismissAction = onDismiss
            // A key handler only fires while focus is inside its element, and a
            // dialog is not focusable by default.
            attributes.append(.init(name: "tabindex", value: "-1"))
            attributes.append(.init(name: "class", value: dialogBackdropClassName))
        case .div:
            tagName = "div"
        case .article:
            tagName = "article"
        case .section:
            tagName = "section"
        case .form:
            tagName = "form"
        case .label(let text):
            tagName = "label"
            if let text { children.append(.text(text)) }
        case .footer:
            tagName = "footer"
        case .template(let name):
            tagName = "template"
            attributes.append(.init(name: "data-swiftwebui-template", value: name))
        case .element(let tag):
            // Verbatim, casing included: the foreign elements this exists for
            // (`viewBox` on `svg`, `clipPath`) are the ones that care.
            tagName = tag
        }

        let loweredChildren = container.children.flatMap {
            flattenedChildren(of: lower($0, modifiers: [], metadata: &metadata))
        }
        children.append(contentsOf: sharesOneGridCell ? loweredChildren.map(inOneGridCell) : loweredChildren)
        return element(
            tagName: tagName,
            baseAttributes: attributes,
            baseStyles: styles,
            modifiers: modifiers,
            children: children,
            presentation: presentation,
            dismissAction: dismissAction
        )
    }

    private func lowerGroup(
        _ children: [ViewNode],
        modifiers: [ViewModifierNode],
        metadata: inout ViewDocumentMetadata
    ) -> WebNode {
        let lowered = children.flatMap {
            flattenedChildren(of: lower($0, modifiers: [], metadata: &metadata))
        }
        guard !modifiers.isEmpty else { return .fragment(lowered) }
        return element(tagName: "div", modifiers: modifiers, children: lowered)
    }

    private func lower(
        _ control: TabControlNode,
        modifiers: [ViewModifierNode],
        metadata: inout ViewDocumentMetadata
    ) -> WebNode {
        let stateKey = control.state.map { webStateKey($0.target) }
        var wrapperAttributes = [
            WebAttribute(
                name: control.kind == .bar ? "data-swiftwebui-tab-bar" : "data-swiftwebui-tab-view",
                value: "true"
            ),
            WebAttribute(
                name: "class",
                value: control.kind == .bar ? "swiftwebui-tab-bar" : "swiftwebui-tab-view"
            ),
        ]
        if let stateKey, let state = control.state {
            wrapperAttributes.append(.init(name: "data-swiftwebui-state-key", value: stateKey))
            wrapperAttributes.append(.init(
                name: "data-swiftwebui-state-initial-value",
                value: webClientValueString(state.initialValue)
            ))
        }

        let wrapperStyles: [WebStyleDeclaration]
        switch control.kind {
        case .bar:
            wrapperStyles = stackStyles(direction: "row", alignment: .center, spacing: nil)
        case .view:
            wrapperStyles = stackStyles(direction: "column", alignment: .center, spacing: .px(12))
        }

        var tabListAttributes = [
            WebAttribute(name: "role", value: "tablist"),
            WebAttribute(name: "class", value: "swiftwebui-tab-list"),
        ]
        if let stateKey, let state = control.state {
            tabListAttributes.append(.init(name: "data-swiftwebui-state-key", value: stateKey))
            tabListAttributes.append(.init(
                name: "data-swiftwebui-state-initial-value",
                value: webClientValueString(state.initialValue)
            ))
        }

        let selectedStyles = tabStyles(selected: true)
        let unselectedStyles = tabStyles(selected: false)
        let tabButtons = control.tabs.map { tab in
            let selected = tab.value == control.selection
            var attributes = [
                WebAttribute(name: "type", value: "button"),
                WebAttribute(name: "role", value: "tab"),
                WebAttribute(name: "aria-selected", value: selected ? "true" : "false"),
            ]
            var action: ActionIntent?
            var variants: [WebStyleVariant] = []
            if let state = control.state {
                attributes.append(.init(name: "data-swiftwebui-selected", value: selected ? "true" : "false"))
                action = .setState(.init(target: state.target, value: tab.value))
                variants = [
                    .init(classAttributeName: "data-swiftwebui-selected-class", styles: selectedStyles),
                    .init(classAttributeName: "data-swiftwebui-unselected-class", styles: unselectedStyles),
                ]
            }
            attributes.append(.init(
                name: "class",
                value: selected ? "swiftwebui-tab swiftwebui-tab-selected" : "swiftwebui-tab"
            ))
            return WebNode.element(.init(
                tagName: "button",
                attributes: attributes,
                styles: selected ? selectedStyles : unselectedStyles,
                styleVariants: variants,
                children: flattenedChildren(of: lower(tab.label, modifiers: [], metadata: &metadata)),
                action: action
            ))
        }

        var children: [WebNode] = [
            .element(.init(
                tagName: "div",
                attributes: tabListAttributes,
                styles: stackStyles(direction: "row", alignment: .center, spacing: .px(8)),
                children: tabButtons
            ))
        ]
        if control.kind == .view {
            children.append(contentsOf: control.tabs.map { tab in
                let selected = tab.value == control.selection
                var attributes = [
                    WebAttribute(name: "role", value: "tabpanel"),
                    WebAttribute(name: "class", value: "swiftwebui-tab-panel"),
                ]
                if !selected { attributes.append(.init(name: "hidden", value: "hidden")) }
                if let stateKey {
                    attributes.append(.init(name: "data-swiftwebui-state-panel-key", value: stateKey))
                    attributes.append(.init(
                        name: "data-swiftwebui-state-panel-value",
                        value: webClientValueString(tab.value)
                    ))
                }
                return .element(.init(
                    tagName: "div",
                    attributes: attributes,
                    children: flattenedChildren(of: lower(tab.content, modifiers: [], metadata: &metadata))
                ))
            })
        }

        return element(
            tagName: "div",
            baseAttributes: wrapperAttributes,
            baseStyles: wrapperStyles,
            modifiers: modifiers,
            children: children
        )
    }

    /// Lowers ``Table`` to the markup a table actually is.
    ///
    /// The rows arrive already ordered, so nothing here decides what a sort means;
    /// what this owns is the presentation of one — a header cell that is a button
    /// when its column can be sorted by, the `aria-sort` that tells a screen reader
    /// which column is the live one, and the indicator beside the active title.
    ///
    /// Every default declaration is inline on its element, so an application
    /// modifier on the table wins by being applied after. The named classes exist
    /// for the rules inline declarations cannot express, and carry no styling of
    /// their own.
    private func lower(
        _ table: TableNode,
        modifiers: [ViewModifierNode],
        metadata: inout ViewDocumentMetadata
    ) -> WebNode {
        var children: [WebNode] = []

        if table.showsHeader {
            let headerCells = table.columns.map { column in
                headerCell(column, isSticky: table.headerIsSticky, metadata: &metadata)
            }
            children.append(.element(.init(
                tagName: "thead",
                attributes: [.init(name: "class", value: "swiftwebui-table-header")],
                children: [.element(.init(tagName: "tr", children: headerCells))]
            )))
        }

        func bodyRow(_ row: TableNode.Row) -> WebNode {
            var background: [WebStyleDeclaration] = []
            if let rowBackground = row.background {
                background.append(rowBackground.color.map { .init(name: "background-color", value: $0.rawValue) }
                    ?? .init(name: "background", value: rowBackground.rawCSSValue))
            }
            // A rounded cell does not clip the row's background, so a rounded row
            // is painted cell by cell instead.
            let paintsCells = table.rowCornerRadius != nil
            let lastIndex = min(row.cells.count, table.columns.count) - 1
            let cells = zip(row.cells, table.columns).enumerated().map { index, pair in
                let (cell, column) = pair
                var styles = bodyCellStyles(column, separatesRows: table.rowSpacing != nil)
                if let radius = table.rowCornerRadius {
                    styles += rowCornerStyles(radius, isFirst: index == 0, isLast: index == lastIndex)
                }
                if paintsCells { styles += background }
                return WebNode.element(.init(
                    tagName: "td",
                    attributes: [.init(name: "class", value: "swiftwebui-table-cell")],
                    styles: styles,
                    children: flattenedChildren(of: lower(cell, modifiers: [], metadata: &metadata))
                ))
            }
            // Row styling lands on the row, so every cell inherits it.
            return element(
                tagName: "tr",
                baseAttributes: [.init(name: "class", value: "swiftwebui-table-row")],
                baseStyles: paintsCells ? [] : background,
                modifiers: row.modifiers,
                children: cells
            )
        }

        for section in table.sections {
            var rows: [WebNode] = []
            var attributes: [WebAttribute] = []
            if let title = section.title {
                attributes.append(.init(name: "class", value: "swiftwebui-table-section"))
                rows.append(sectionHeaderRow(title, modifiers: section.titleModifiers, table: table))
            }
            for row in section.rows { rows.append(bodyRow(row)) }
            children.append(.element(.init(tagName: "tbody", attributes: attributes, children: rows)))
        }

        return element(
            tagName: "table",
            baseAttributes: [.init(name: "class", value: "swiftwebui-table")],
            baseStyles: tableStyles(table),
            modifiers: modifiers,
            children: children
        )
    }

    /// The title row of a table section: one `th` spanning every column, a header
    /// for the rows of its `tbody`.
    ///
    /// The section's own styling lands on that cell, where the defaults are, and
    /// replaces each default it sets rather than following it: a background
    /// replaces the header background, a font weight the semibold, an alignment
    /// the leading `text-align`.
    private func sectionHeaderRow(_ title: String, modifiers: [ViewModifierNode], table: TableNode) -> WebNode {
        var styles: [WebStyleDeclaration] = [
            .init(name: "padding", value: "0.5rem 0.75rem"),
            .init(name: "font-weight", value: "600"),
            .init(name: "text-align", value: "left"),
            .init(name: "background-color", value: "var(--swiftwebui-table-header-background, #f6f6f6)"),
        ]
        if table.rowSpacing == nil {
            styles.append(.init(name: "border-bottom", value: "1px solid var(--swiftwebui-table-border, #e0e0e0)"))
        }
        if let radius = table.rowCornerRadius {
            styles += rowCornerStyles(radius, isFirst: true, isLast: true)
        }
        // The modifiers are lowered as they would be on any element; only the
        // declarations they make are kept, after the defaults they replace.
        if !modifiers.isEmpty, case .element(let styled) = element(tagName: "th", modifiers: modifiers) {
            var overridden = styled.styles.map { $0.name }
            // A `background` shorthand resets the background colour as well.
            if overridden.contains("background") { overridden.append("background-color") }
            styles.removeAll { overridden.contains($0.name) }
            styles += styled.styles
        }
        let cell = WebNode.element(.init(
            tagName: "th",
            attributes: [
                .init(name: "class", value: "swiftwebui-table-section-header"),
                .init(name: "colspan", value: "\(max(table.columns.count, 1))"),
                .init(name: "scope", value: "rowgroup"),
            ],
            styles: styles,
            children: [.text(title)]
        ))
        return .element(.init(tagName: "tr", children: [cell]))
    }

    /// One `th`, as a sort button when the column can be sorted by and as plain
    /// text when it cannot.
    private func headerCell(
        _ column: TableNode.Column,
        isSticky: Bool,
        metadata: inout ViewDocumentMetadata
    ) -> WebNode {
        var attributes = [
            WebAttribute(name: "class", value: "swiftwebui-table-header-cell"),
            WebAttribute(name: "scope", value: "col"),
        ]
        if column.sortAction != nil {
            attributes.append(.init(name: "aria-sort", value: ariaSortValue(column.sortOrder)))
        }

        var children: [WebNode] = []
        if let sortAction = column.sortAction {
            var labelChildren: [WebNode] = [.text(column.title)]
            if let sortOrder = column.sortOrder {
                labelChildren.append(.element(.init(
                    tagName: "span",
                    attributes: [
                        .init(name: "class", value: "swiftwebui-table-sort-indicator"),
                        .init(name: "aria-hidden", value: "true"),
                    ],
                    children: [.text(sortOrder == .ascending ? "\u{25B2}" : "\u{25BC}")]
                )))
            }
            children.append(.element(.init(
                tagName: "button",
                attributes: [
                    .init(name: "class", value: "swiftwebui-table-sort"),
                    .init(name: "type", value: "button"),
                ],
                styles: sortButtonStyles(column),
                children: labelChildren,
                action: sortAction
            )))
        } else {
            children.append(.text(column.title))
        }

        return .element(.init(
            tagName: "th",
            attributes: attributes,
            styles: headerCellStyles(column, isSticky: isSticky),
            children: children
        ))
    }

    /// The table element's own defaults.
    ///
    /// Rows that stand apart or are rounded need the borders kept separate: a
    /// collapsed table has no spacing between cells, and a browser ignores
    /// `border-radius` on the cells of one. The horizontal spacing stays zero so
    /// the cells of a row still meet.
    private func tableStyles(_ table: TableNode) -> [WebStyleDeclaration] {
        var styles = [style(Width(.percent(100)).cssDeclaration)]
        if table.rowSpacing != nil || table.rowCornerRadius != nil {
            styles.append(style(BorderCollapse(.separate).cssDeclaration))
            let spacing = if let rowSpacing = table.rowSpacing {
                BorderSpacing(.zero, rowSpacing)
            } else {
                BorderSpacing(.zero)
            }
            styles.append(style(spacing.cssDeclaration))
        } else {
            styles.append(style(BorderCollapse(.collapse).cssDeclaration))
        }
        styles.append(style(RawProperty("table-layout", table.columnLayout == .fixed ? "fixed" : "auto").cssDeclaration))
        styles.append(.init(name: "text-align", value: "left"))
        return styles
    }

    private func headerCellStyles(_ column: TableNode.Column, isSticky: Bool) -> [WebStyleDeclaration] {
        var styles: [WebStyleDeclaration] = [
            .init(name: "padding", value: "0.5rem 0.75rem"),
            .init(name: "font-weight", value: "600"),
            .init(name: "text-align", value: textAlignmentValue(column.alignment)),
            .init(name: "background-color", value: "var(--swiftwebui-table-header-background, #f6f6f6)"),
            .init(name: "border-bottom", value: "1px solid var(--swiftwebui-table-border, #e0e0e0)"),
            .init(name: "white-space", value: "nowrap"),
        ]
        if let width = column.width { styles.append(style(Width(width).cssDeclaration)) }
        if isSticky {
            styles.append(style(Position(.sticky).cssDeclaration))
            styles.append(style(Top(SwiftCSS.Length.zero).cssDeclaration))
            styles.append(style(ZIndex(1).cssDeclaration))
        }
        return styles
    }

    /// A body cell's defaults. Rows that stand apart are separated by their gap,
    /// so they drop the divider line.
    private func bodyCellStyles(_ column: TableNode.Column, separatesRows: Bool) -> [WebStyleDeclaration] {
        var styles: [WebStyleDeclaration] = [
            .init(name: "padding", value: "0.5rem 0.75rem"),
            .init(name: "text-align", value: textAlignmentValue(column.alignment)),
            .init(name: "vertical-align", value: "middle"),
        ]
        if !separatesRows {
            styles.append(.init(name: "border-bottom", value: "1px solid var(--swiftwebui-table-border, #e0e0e0)"))
        }
        return styles
    }

    /// The corners a body cell takes when rows are rounded: the left ones on the
    /// first cell, the right ones on the last, all four on a cell that is both.
    private func rowCornerStyles(_ radius: SwiftCSS.Length, isFirst: Bool, isLast: Bool) -> [WebStyleDeclaration] {
        var styles: [WebStyleDeclaration] = []
        if isFirst {
            styles.append(style(BorderTopLeftRadius(radius).cssDeclaration))
            styles.append(style(BorderBottomLeftRadius(radius).cssDeclaration))
        }
        if isLast {
            styles.append(style(BorderTopRightRadius(radius).cssDeclaration))
            styles.append(style(BorderBottomRightRadius(radius).cssDeclaration))
        }
        return styles
    }

    /// A header button that looks like the header text it replaces.
    ///
    /// The inherited declarations are not decoration. A browser's own stylesheet
    /// gives every form control its own font, casing, and spacing, so a header
    /// styled by an application — small capitals with a little tracking, the
    /// usual — would keep that styling on the columns it cannot sort by and
    /// quietly lose it on the ones it can.
    private func sortButtonStyles(_ column: TableNode.Column) -> [WebStyleDeclaration] {
        [
            .init(name: "display", value: "inline-flex"),
            .init(name: "align-items", value: "center"),
            .init(name: "gap", value: "4px"),
            .init(name: "padding", value: "0"),
            .init(name: "border", value: "0"),
            .init(name: "background", value: "none"),
            .init(name: "color", value: "inherit"),
            .init(name: "font", value: "inherit"),
            .init(name: "text-transform", value: "inherit"),
            .init(name: "letter-spacing", value: "inherit"),
            .init(name: "text-align", value: textAlignmentValue(column.alignment)),
            .init(name: "cursor", value: "pointer"),
        ]
    }

    private func element(
        tagName: String,
        baseAttributes: [WebAttribute] = [],
        baseStyles: [WebStyleDeclaration] = [],
        modifiers: [ViewModifierNode],
        children: [WebNode] = [],
        action baseAction: ActionIntent? = nil,
        presentation: DialogPresentation? = nil,
        dismissAction: ActionIntent? = nil
    ) -> WebNode {
        var attributes: [WebAttribute] = []
        var classNames: [String] = []
        var identifier: String?
        var styles = baseStyles
        var action = baseAction
        var requestsFocus = false
        var keyActions: [KeyAction] = []
        var transitionPhases: TransitionPhases?
        var dragSource: DragSource?
        var dropTarget: DropTarget?

        for attribute in baseAttributes {
            collect(attribute, attributes: &attributes, classNames: &classNames, identifier: &identifier)
        }

        for modifier in modifiers {
            switch modifier {
            case .navigationTitle, .navigationIcon, .stylesheet: break
            case .cssClass(let name): classNames.append(name)
            case .identifier(let value): identifier = value
            case .attribute(let name, let value):
                collect(.init(name: name, value: value), attributes: &attributes, classNames: &classNames, identifier: &identifier)
            case .bindText(let field): attributes.append(.init(name: "data-swiftwebui-bind-text", value: field))
            case .bindAttribute(let name, let field): attributes.append(.init(name: "data-swiftwebui-bind-attribute-\(name)", value: field))
            case .display(let value): styles.append(style(Display(value).cssDeclaration))
            case .gridTemplateColumns(let value): styles.append(style(GridTemplateColumns(value).cssDeclaration))
            case .justifyContent(let value): styles.append(style(JustifyContent(value).cssDeclaration))
            case .flexWrap(let value): styles.append(style(FlexWrap(value).cssDeclaration))
            case .alignItems(let value): styles.append(style(AlignItems(value).cssDeclaration))
            case .alignSelf(let value): styles.append(style(AlignSelf(value).cssDeclaration))
            case .flexGrow(let value): styles.append(style(FlexGrow(value).cssDeclaration))
            case .flexShrink(let value): styles.append(style(FlexShrink(value).cssDeclaration))
            case .flexBasis(let value): styles.append(style(FlexBasis(value).cssDeclaration))
            case .margin(let edges, let value): styles.append(contentsOf: edgeStyles(prefix: "margin", edges: edges, value: value))
            case .padding(let edges, let value): styles.append(contentsOf: edgeStyles(prefix: "padding", edges: edges, value: value))
            case .frame(let width, let height, let maxWidth):
                if let width { styles.append(style(Width(width).cssDeclaration)) }
                if let height { styles.append(style(Height(height).cssDeclaration)) }
                if let maxWidth { styles.append(style(MaxWidth(maxWidth).cssDeclaration)) }
            case .width(let value): styles.append(style(Width(value).cssDeclaration))
            case .minWidth(let value): styles.append(style(MinWidth(value).cssDeclaration))
            case .maxWidth(let value): styles.append(style(MaxWidth(value).cssDeclaration))
            case .height(let value): styles.append(style(Height(value).cssDeclaration))
            case .minHeight(let value): styles.append(style(MinHeight(value).cssDeclaration))
            case .maxHeight(let value): styles.append(style(MaxHeight(value).cssDeclaration))
            case .background(let background):
                styles.append(background.color.map { .init(name: "background-color", value: $0.rawValue) }
                    ?? .init(name: "background", value: background.rawCSSValue))
            case .foregroundStyle(let value): styles.append(.init(name: "color", value: value.rawValue))
            case .fontWeight(let value): styles.append(style(FontWeight(value).cssDeclaration))
            case .font(let value): styles.append(contentsOf: fontStyles(value))
            case .letterSpacing(let value): styles.append(style(LetterSpacing(value).cssDeclaration))
            case .textTransform(let value): styles.append(.init(name: "text-transform", value: textTransformValue(value)))
            case .wordBreak(let value): styles.append(style(WordBreak(value).cssDeclaration))
            case .whiteSpace(let value): styles.append(style(WhiteSpace(value).cssDeclaration))
            case .textOverflow(let value): styles.append(style(TextOverflow(value).cssDeclaration))
            case .lineLimit(let minimum, let maximum):
                if let maximum {
                    // SwiftCSS's `line-clamp`. The prefixed form is the one
                    // browsers implement and it does nothing unless all four of
                    // its declarations are present; the unprefixed property
                    // rides along for the day one reads it.
                    styles.append(style(Display(.webkitBox).cssDeclaration))
                    styles.append(style(WebkitBoxOrient(.vertical).cssDeclaration))
                    styles.append(style(WebkitLineClamp(maximum).cssDeclaration))
                    styles.append(style(LineClamp(maximum).cssDeclaration))
                    styles.append(style(Overflow(.hidden).cssDeclaration))
                } else if minimum != nil {
                    // A minimum alone still needs a block: `min-height` does
                    // nothing on the inline box text lowers to.
                    styles.append(style(Display(.block).cssDeclaration))
                }
                if let minimum {
                    // Reserved in the element's own line height, so it holds
                    // whatever font and `line-height` the text is set in.
                    styles.append(style(MinHeight(.lh(Double(minimum))).cssDeclaration))
                }
            case .lineHeight(let value): styles.append(.init(name: "line-height", value: value.rawValue))
            case .textAlign(let value): styles.append(.init(name: "text-align", value: textAlignmentValue(value)))
            case .textDecoration(let value): styles.append(.init(name: "text-decoration", value: textDecorationValue(value)))
            case .opacity(let value): styles.append(style(Opacity(value).cssDeclaration))
            case .transform(let value): styles.append(style(Transform(value).cssDeclaration))
            case .transition(let value): styles.append(style(Transition(value).cssDeclaration))
            case .backdropFilter(let value): styles.append(style(BackdropFilter(value).cssDeclaration))
            case .overflow(let value): styles.append(style(Overflow(value).cssDeclaration))
            case .objectFit(let value): styles.append(style(ObjectFit(value).cssDeclaration))
            case .aspectRatio(let value): styles.append(style(value.cssDeclaration))
            case .objectPosition(let value): styles.append(style(value.cssDeclaration))
            case .pointerEvents(let value): styles.append(style(PointerEvents(value).cssDeclaration))
            case .cursor(let value): styles.append(style(Cursor(value).cssDeclaration))
            case .position(let value): styles.append(style(Position(value).cssDeclaration))
            case .top(let value): styles.append(style(Top(value).cssDeclaration))
            case .right(let value): styles.append(style(Right(value).cssDeclaration))
            case .bottom(let value): styles.append(style(Bottom(value).cssDeclaration))
            case .left(let value): styles.append(style(Left(value).cssDeclaration))
            case .inset(let edges, let value): styles.append(contentsOf: insetStyles(edges: edges, value: value))
            case .zIndex(let value): styles.append(style(ZIndex(value).cssDeclaration))
            case .resize(let value): styles.append(style(Resize(value).cssDeclaration))
            case .outline(let value): styles.append(style(Outline(value).cssDeclaration))
            case .scrollMarginTop(let value): styles.append(style(ScrollMarginTop(value).cssDeclaration))
            case .scrollbarWidth(let value): styles.append(style(ScrollbarWidth(value).cssDeclaration))
            case .cornerRadius(let value): styles.append(style(BorderRadius(value).cssDeclaration))
            case .clipShape(.capsule): styles.append(style(BorderRadius(.px(999)).cssDeclaration))
            case .border(let value): styles.append(style(value.cssDeclaration))
            case .borderParts(let width, let lineStyle, let color):
                styles.append(.init(name: "border", value: "\(width.rawValue) \(lineStyle.rawValue) \(color.rawValue)"))
            case .borderEdges(let edges, let value): styles.append(contentsOf: borderEdgeStyles(edges: edges, value: value))
            case .shadow(let value): styles.append(style(value.cssDeclaration))
            case .gap(let value): styles.append(style(Gap(value).cssDeclaration))
            case .buttonStyle(let token):
                if let className = token.className { classNames.append(className) }
                styles.append(contentsOf: token.declarations.map(style))
            case .setState(let mutation): action = .setState(mutation)
            case .defaultFocus: requestsFocus = true
            case .onKeyDown(let key, let keyAction): keyActions.append(.init(key: key, action: keyAction))
            case .transitionPhases(let phases): transitionPhases = phases
            case .onDrag(let source):
                // Modifiers arrive innermost first; as in SwiftUI, the one nearest
                // the view wins.
                if dragSource == nil { dragSource = source }
                // A drag source is a native HTML one: without the attribute the
                // browser never starts a drag on most elements.
                attributes.append(.init(name: "draggable", value: "true"))
            case .onDrop(let target):
                if dropTarget == nil { dropTarget = target }
            }
        }

        if !classNames.isEmpty { attributes.append(.init(name: "class", value: classNames.joined(separator: " "))) }
        if let identifier { attributes.append(.init(name: "id", value: identifier)) }
        return .element(.init(
            tagName: tagName,
            attributes: attributes,
            styles: styles,
            children: children,
            action: action,
            requestsFocus: requestsFocus,
            keyActions: keyActions,
            presentation: presentation,
            dismissAction: dismissAction,
            transitionPhases: transitionPhases,
            dragSource: dragSource,
            dropTarget: dropTarget
        ))
    }

    private func collect(
        _ attribute: WebAttribute,
        attributes: inout [WebAttribute],
        classNames: inout [String],
        identifier: inout String?
    ) {
        switch attribute.name {
        case "class": classNames.append(attribute.value)
        case "id": identifier = attribute.value
        default: attributes.append(attribute)
        }
    }

    private func stackStyles(
        direction: String,
        alignment: Alignment,
        spacing: SwiftCSS.Length?
    ) -> [WebStyleDeclaration] {
        // A column stacks along the block axis, so its children line up on the
        // inline one; a row is the other way round.
        let crossAxis: LayoutAxis = direction == "column" ? .inline : .block
        var styles = [
            style(Display(.flex).cssDeclaration),
            WebStyleDeclaration(name: "flex-direction", value: direction),
            WebStyleDeclaration(name: "align-items", value: alignmentValue(alignment, crossAxis: crossAxis)),
        ]
        if let spacing { styles.append(style(Gap(spacing).cssDeclaration)) }
        return styles
    }

    /// Lowers ``ContainerKind/layered(alignment:)``.
    ///
    /// A grid, not absolute positioning: absolutely-positioned children are out
    /// of flow, so the stack would collapse to zero height instead of sizing to
    /// its largest child.
    private func layeredStyles(alignment: Alignment) -> [WebStyleDeclaration] {
        [
            style(Display(.grid).cssDeclaration),
            style(AlignItems(layeredBlockAlignment(alignment)).cssDeclaration),
            style(JustifyItems(layeredInlineAlignment(alignment)).cssDeclaration),
        ]
    }

    /// Wraps a layered child so it shares the single grid cell with its siblings.
    ///
    /// The lowerer builds children generically, so the declaration cannot be
    /// merged into the child itself. The extra element is visible in the output.
    private func inOneGridCell(_ child: WebNode) -> WebNode {
        .element(.init(
            tagName: "div",
            styles: [style(GridArea("1 / 1").cssDeclaration)],
            children: [child]
        ))
    }

    private func borderEdgeStyles(edges: Edge.Set, value: String) -> [WebStyleDeclaration] {
        if edges == .all { return [style(SwiftCSS.Border(value).cssDeclaration)] }
        var styles: [WebStyleDeclaration] = []
        if edges.contains(.top) { styles.append(style(BorderTop(value).cssDeclaration)) }
        if edges.contains(.leading) { styles.append(style(BorderLeft(value).cssDeclaration)) }
        if edges.contains(.bottom) { styles.append(style(BorderBottom(value).cssDeclaration)) }
        if edges.contains(.trailing) { styles.append(style(BorderRight(value).cssDeclaration)) }
        return styles
    }

    /// Lowers `.inset(_:_:)`.
    ///
    /// `.all` collapses to the `inset` shorthand. Anything narrower expands to the
    /// individual physical properties, because CSS has no `inset-top` — which is why
    /// this cannot reuse ``edgeStyles(prefix:edges:value:)``.
    private func insetStyles(edges: Edge.Set, value: SwiftCSS.Length) -> [WebStyleDeclaration] {
        if edges == .all { return [style(Inset(value).cssDeclaration)] }
        var styles: [WebStyleDeclaration] = []
        if edges.contains(.top) { styles.append(style(Top(value).cssDeclaration)) }
        if edges.contains(.leading) { styles.append(style(Left(value).cssDeclaration)) }
        if edges.contains(.bottom) { styles.append(style(Bottom(value).cssDeclaration)) }
        if edges.contains(.trailing) { styles.append(style(Right(value).cssDeclaration)) }
        return styles
    }

    private func edgeStyles(
        prefix: String,
        edges: Edge.Set,
        value: SwiftCSS.Length
    ) -> [WebStyleDeclaration] {
        if edges == .all { return [.init(name: prefix, value: value.rawValue)] }
        var styles: [WebStyleDeclaration] = []
        if edges.contains(.top) { styles.append(.init(name: "\(prefix)-top", value: value.rawValue)) }
        if edges.contains(.leading) { styles.append(.init(name: "\(prefix)-left", value: value.rawValue)) }
        if edges.contains(.bottom) { styles.append(.init(name: "\(prefix)-bottom", value: value.rawValue)) }
        if edges.contains(.trailing) { styles.append(.init(name: "\(prefix)-right", value: value.rawValue)) }
        return styles
    }

    private func fontStyles(_ font: Font) -> [WebStyleDeclaration] {
        var styles = [WebStyleDeclaration(name: "font-size", value: "\(formatNumber(font.size))px")]
        if let weight = font.weight { styles.append(.init(name: "font-weight", value: String(weight.numericValue))) }
        if let family = font.design.flatMap(fontFamily) { styles.append(.init(name: "font-family", value: family)) }
        return styles
    }

    private func tabStyles(selected: Bool) -> [WebStyleDeclaration] {
        [
            .init(name: "display", value: "inline-flex"),
            .init(name: "align-items", value: "center"),
            .init(name: "gap", value: "6px"),
            .init(name: "padding", value: "0.5rem 0.875rem"),
            .init(name: "border-radius", value: "999px"),
            .init(name: "border", value: "1px solid #000"),
            .init(name: "background-color", value: selected ? "#000" : "#fff"),
            .init(name: "color", value: selected ? "#fff" : "#000"),
            .init(name: "font-weight", value: selected ? "700" : "600"),
        ]
    }

    private func style(_ declaration: SwiftCSS.CSSDeclaration) -> WebStyleDeclaration {
        switch declaration {
        case .property(let node): .init(name: node.property, value: node.value)
        case .raw(let node): .init(name: node.property, value: node.value)
        }
    }

    private func plainTextOrLowered(
        _ node: ViewNode,
        metadata: inout ViewDocumentMetadata
    ) -> [WebNode] {
        if case .text(let text) = node { return [.text(text.content)] }
        return flattenedChildren(of: lower(node, modifiers: [], metadata: &metadata))
    }

    private func flattenedChildren(of node: WebNode) -> [WebNode] {
        switch node {
        case .empty: []
        case .fragment(let children): children
        default: [node]
        }
    }
}

private func tagName(for role: SemanticRole) -> String {
    switch role {
    case .span: "span"
    case .p: "p"
    case .h1: "h1"
    case .h2: "h2"
    case .h3: "h3"
    case .h4: "h4"
    case .h5: "h5"
    case .h6: "h6"
    }
}

/// Where one axis of an ``Alignment`` puts its content.
private enum AxisPlacement {
    case start
    case center
    case end
}

/// The two axes a container aligns on: block runs top to bottom, inline leading
/// to trailing.
private enum LayoutAxis {
    case block
    case inline
}

/// The half of `alignment` that names `axis`.
///
/// An ``Alignment`` names at most one edge per axis, so an axis it leaves
/// unnamed centres.
private func placement(of alignment: Alignment, on axis: LayoutAxis) -> AxisPlacement {
    switch axis {
    case .block:
        switch alignment {
        case .top, .topLeading, .topTrailing: .start
        case .bottom, .bottomLeading, .bottomTrailing: .end
        case .leading, .center, .trailing: .center
        }
    case .inline:
        switch alignment {
        case .leading, .topLeading, .bottomLeading: .start
        case .trailing, .topTrailing, .bottomTrailing: .end
        case .top, .center, .bottom: .center
        }
    }
}

/// The block-axis half of a layered stack's alignment.
private func layeredBlockAlignment(_ alignment: Alignment) -> AlignItemsValue {
    switch placement(of: alignment, on: .block) {
    case .start: .start
    case .center: .center
    case .end: .end
    }
}

/// The inline-axis half of a layered stack's alignment.
private func layeredInlineAlignment(_ alignment: Alignment) -> JustifyItemsValue {
    switch placement(of: alignment, on: .inline) {
    case .start: .start
    case .center: .center
    case .end: .end
    }
}

/// The `align-items` keyword for a flex stack whose cross axis is `crossAxis`.
///
/// A stack only aligns its children on the cross axis, so a corner alignment
/// contributes just the half naming that axis. An alignment that names no
/// cross-axis edge falls back to the edge it does name, so a stack still honours
/// an alignment written for the other axis — `VStack(alignment: .top)` keeps
/// aligning to the start.
private func alignmentValue(_ alignment: Alignment, crossAxis: LayoutAxis) -> String {
    let cross = placement(of: alignment, on: crossAxis)
    let main = placement(of: alignment, on: crossAxis == .block ? .inline : .block)
    switch cross == .center ? main : cross {
    case .start: return "flex-start"
    case .center: return "center"
    case .end: return "flex-end"
    }
}

private func textTransformValue(_ value: TextTransform) -> String {
    switch value {
    case .none: "none"
    case .uppercase: "uppercase"
    case .lowercase: "lowercase"
    case .capitalize: "capitalize"
    }
}

/// What `aria-sort` says about a sortable column: the live one names its
/// direction, and every other sortable column says it is not the one.
private func ariaSortValue(_ order: TableSortOrder?) -> String {
    switch order {
    case .ascending: "ascending"
    case .descending: "descending"
    case .none: "none"
    }
}

private func textAlignmentValue(_ value: TextAlignment) -> String {
    switch value {
    case .leading: "left"
    case .center: "center"
    case .trailing: "right"
    case .justified: "justify"
    }
}

private func textDecorationValue(_ value: TextDecoration) -> String {
    switch value {
    case .none: "none"
    case .underline: "underline"
    case .lineThrough: "line-through"
    case .overline: "overline"
    }
}

private func fontFamily(_ design: Font.Design) -> String? {
    switch design {
    case .default: nil
    case .serif: "ui-serif, Georgia, Cambria, \"Times New Roman\", Times, serif"
    case .rounded: "ui-rounded, \"SF Pro Rounded\", \"Nunito Sans\", system-ui, sans-serif"
    case .monospaced: "ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, \"Liberation Mono\", monospace"
    }
}

private func formatNumber(_ value: Double) -> String {
    value.rounded() == value ? String(Int(value)) : String(value)
}

private extension ViewNode {
    /// Whether lowering this node hands its modifiers on to the node it wraps, so
    /// they are the wrapped node's to collect.
    var carriesModifiersInward: Bool {
        switch self {
        case .modified, .keyed: true
        default: false
        }
    }
}
