//
//  ForEach.swift
//  swift-web-ui
//
//  Created by Damian Van de Kauter on 20/07/2026.
//

/// A view for each element of a collection, or, in a ``Table``'s `rows:`
/// builder, table rows for each element.
public struct ForEach<Data: Sequence, Content> {
    public let data: Data
    public let content: (Data.Element) -> Content

    /// Derives the identity of one element, or `nil` when the collection is unkeyed.
    let identify: ((Data.Element) -> ViewIdentityToken)?

    init(data: Data, content: @escaping (Data.Element) -> Content, identify: ((Data.Element) -> ViewIdentityToken)?) {
        self.data = data
        self.content = content
        self.identify = identify
    }
}

extension ForEach: View where Content: View {
    public typealias Body = Never

    /// Creates an unkeyed collection.
    ///
    /// Rows are identified by position, so inserting or removing an element shifts the
    /// state of every row after it. Prefer `init(_:id:content:)` when rows own state.
    public init(
        _ data: Data,
        @ViewBuilder content: @escaping (Data.Element) -> Content
    ) {
        self.data = data
        self.content = content
        self.identify = nil
    }

    /// Creates a keyed collection.
    ///
    /// Row state follows its element through insertion, removal, and reordering.
    public init<ID: ViewIdentifiable>(
        _ data: Data,
        id: @escaping (Data.Element) -> ID,
        @ViewBuilder content: @escaping (Data.Element) -> Content
    ) {
        self.data = data
        self.content = content
        self.identify = { id($0).viewIdentityToken }
    }

    public var body: Never { fatalError("ForEach primitive body unavailable") }

    public func makeViewNode(in context: ViewContext) -> ViewNode {
        var nodes: [ViewNode] = []
        for (index, element) in data.enumerated() {
            if let identify {
                let token = identify(element)
                let row = content(element).makeViewNode(in: context.appending(.identified(token)))
                nodes.append(.keyed(token, row))
            } else {
                nodes.append(content(element).makeViewNode(in: context.child(index)))
            }
        }
        return .group(nodes)
    }
}

public extension ForEach where Content: View, Data.Element: Identifiable, Data.Element.ID: ViewIdentifiable {
    /// Creates a collection keyed by each element's own identity.
    init(
        _ data: Data,
        @ViewBuilder content: @escaping (Data.Element) -> Content
    ) {
        self.init(data, id: { $0.id }, content: content)
    }
}

public extension ForEach {
    /// Table rows for each element, in a ``Table``'s `rows:` builder.
    ///
    /// Rows take their identity from the table's own `id:`, so this needs none.
    init<Row>(
        _ data: Data,
        @TableRowBuilder<Row> rows: @escaping (Data.Element) -> TableRows<Row>
    ) where Content == TableRows<Row> {
        self.init(data: data, content: rows, identify: nil)
    }
}
