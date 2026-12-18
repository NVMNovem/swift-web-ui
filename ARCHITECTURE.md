# Architecture

SwiftWebUI separates renderer-neutral view intent from static-site infrastructure.

## Module structure

```text
Application View
      |
      v
SwiftWebUI
  View, ViewBuilder, views, modifiers, State, Binding, ActionIntent
      |
      v
Concrete ViewNode
      |
      v
ViewNodeToWebNodeLowerer
      |
      v
Concrete WebNode
      +-----------------------+
      |                       |
      v                       v
SwiftWebUIStatic       SwiftWebUIRuntime
  SwiftHTML/CSS          mounted DOM patches
      |                       |
      v                       v
SwiftHTML/SwiftCSS       browser DOM
      |                       |
      v                       v
HTML/CSS/JS output      click -> State -> reconcile
```

`SwiftWebUI` is the existing public import and is the Embedded-compatible shared core. It depends on SwiftCSS for Embedded-compatible value and declaration types and on SwiftLocalization for localized text, but it does not depend on SwiftHTML or Foundation. It contains no HTML serialization, filesystem access, generated JavaScript, static resource registry, or DOM object.

`SwiftWebUIStatic` depends on the core, SwiftHTML, and SwiftCSS. It may use Foundation where document export needs URLs or filesystem access. It re-exports `SwiftWebUI` so static applications normally need one import.

`SwiftWebUIRuntime` is the browser runtime slice. It depends on the core and JavaScriptKit, installs application-declared external or inline stylesheets into the browser document head, initially mounts `WebNode` into a runtime-only `MountedNode` tree, diffs later `WebNode` values, and mechanically applies `DOMPatch` mutations while retaining browser node identity. It supports one mounted root, positional child reconciliation, and keyed child reconciliation (insert, remove and move) for `ForEach` rows that carry explicit identity, owns the `StateSlotStore` that keeps `@State` alive across rebuilds for subviews at any depth, and owns the `ViewLifecycleStore` behind `onAppear`, `onDisappear`, `task` and `onChange`. State writes and observed changes are coalesced into one rebuild per animation frame. It deliberately does not yet define hydration or routing.

Lifecycle is keyed by view identity, as state slots are, and never travels in `WebNode`. Each build registers the lifecycle modifiers it reaches by `ViewIdentityPath`. A path reached for the first time has appeared, and a path no longer reached has disappeared. What follows from that, such as an action to call or a task to start or cancel, is queued during the build. The root runs it after the DOM shows the build. Static rendering installs no store, so it runs nothing.

`ViewModifier` is the one deliberate type erasure in composition. A modifier cannot name the type of the view it modifies, so `ModifiedContent` hands that view to `body(content:)` as `ViewModifierContent`, a lowering closure. The closure is called once, where the modifier placed it.

## Application entry point and build tooling

`SwiftWebUIRuntime` also owns the application's entry point. `App` supplies `main()`,
`Scene` is what an application's `body` returns, and `Page` is the one scene there is:
a view tree mounted into a named element, with the stylesheets installed before it.
They live in the runtime target and not in the core because starting an application
means installing JavaScriptKit's event loop and touching the document. `Scene` reaches
the concrete page through a protocol requirement rather than an existential, so the
entry point stays within what Embedded Swift compiles. `mount(_:in:)` remains the
lower-level API underneath.

Two command plugins serve packages that depend on this one, both backed by the
`SwiftWebUIBundler` host executable:

- `swift package web` assembles a deployable directory from JavaScriptKit's
  `swift package js` output: the application's `Resources/`, the WASI shim, and an
  `index.html` rendered through `SwiftWebUIStatic.WebDocument` unless the application
  supplies one.
- `swift package web-serve` serves that directory locally.

The bundler runs on the build machine and is never linked into a WebAssembly bundle,
so it may use Foundation. It does not compile anything: compiling to WebAssembly stays
JavaScriptKit's job, because a SwiftPM plugin cannot start a second SwiftPM build of
the same package while its own holds the build directory. This is the "application
build tooling" the ownership rules below refer to, offered as a default; an
application remains free to assemble its output itself.

## Source organization

The logical shared core is physically organized under `Sources/SwiftWebUI/Backend`. `Attributes` contains property wrappers and result builders, `Protocols` contains public protocol boundaries, `Types` contains lightweight semantic/style values, and `Models` groups views, modifiers, styles, and renderer-neutral rendering models. Public views normally have one focused source file each.

Tabular presentation is decided in the same place. `Table` lowers to a `TableNode`
carrying already-ordered rows and the header state of a sort — which column is
active, which way it runs, and what clicking a header asks for — and
`ViewNodeToWebNodeLowerer` turns that into the `table`/`thead`/`tbody` markup and
the element declarations that give it a default look. Sorting itself is
application state written back through a binding, so no renderer holds a
comparator or a sorted copy of the data. A table declared with a `rows:` builder carries its
`TableRow`s and `Section`s as a concrete `TableRows` list, built by
`TableRowBuilder` the way `TableColumnBuilder` builds columns; the `TableNode`
holds one section per `tbody`, and row styling travels as the row's
`ViewModifierNode`s, lowered on the `tr` by the same code as any element. A
section's title-row styling travels the same way, as the section's
`ViewModifierNode`s, and is lowered on its `th`, replacing the defaults it sets.
`Section` and `ForEach` are views only when their content is a view, so the same
names serve the rows builder without type erasure.

`Models/Rendering` keeps the shared pipeline discoverable as one responsibility: semantic `ViewNode` models, concrete `WebNode` presentation models, document metadata, and `ViewNodeToWebNodeLowerer`. Splitting those model declarations across focused files does not add lowering stages or backend semantics. The static and runtime modules remain separate top-level targets and continue to consume the same `LoweredView` output mechanically.

The `Backend` directory is a source-organization convention, not a fourth architectural layer. There is intentionally no catch-all `Core` source folder.

## Concrete view traversal

`View` keeps the SwiftUI-like associated `Body` shape and has a concrete lowering operation:

```swift
public protocol View {
    associatedtype Body: View
    @ViewBuilder var body: Body { get }
    func makeViewNode() -> ViewNode
}
```

Primitive views implement `makeViewNode()` directly. Composed views use the default implementation that lowers their concrete `body`. Traversal never discovers primitive types with casts and never stores an HTML-rendering closure.

The recursive `ViewNode` enum represents DSL semantics: text roles, semantic/layout containers, controls, groups, and modifiers. `ViewNodeToWebNodeLowerer` is the only layer that interprets those semantics. It produces a `LoweredView`: a recursive body `WebNode` plus document-level metadata such as the active navigation title and icon. `WebNode` values contain concrete tag names, canonical `WebAttribute` values, concrete `WebStyleDeclaration` property/value pairs, children, and action intent; document metadata deliberately remains beside that body tree. The lowerer contains no serialized HTML/CSS, DOM object, generated resource, or static class hash.

## Builder composition

`ViewBuilder` preserves concrete types with `TupleView2` through `TupleView10`. Dedicated generic `OptionalView`, `ConditionalView`, `ArrayView`, and `ForEach` carriers cover optional, conditional, and homogeneous repeated content. The single-child expression remains its original concrete type.

The fixed arity is a Swift 6.3.3 Embedded compiler workaround. Parameter packs work in some isolated generic code, but the parameter-pack result-builder specialization used by the spike fails under the Embedded toolchain. Because builders lower immediately to `[ViewNode]`, a future parameter-pack carrier can replace the fixed carriers without changing renderer input.

`AnyView`, `[AnyView]`, `any View`, `[any View]`, and dynamic view casts are not part of normal traversal.

## API direction: SwiftUI outside, HTML and CSS inside

SwiftWebUI exists so that building for the web reads like SwiftUI. That is a
statement about the **public API**, and it has a second half about what is
underneath it:

```text
what an application writes        Text(details).lineLimit(2)        SwiftUI's name and shape
what the lowerer emits            Display(.webkitBox), WebkitLineClamp(2), …   SwiftCSS
what the browser receives         display: -webkit-box; -webkit-line-clamp: 2  plain CSS
```

- **A new view or modifier takes SwiftUI's name, argument labels and overloads
  wherever SwiftUI has the concept.** `lineLimit(_:)` with `Int?`, a closed
  range, the two partial ranges and `reservesSpace:` — not `lineClamp(_:)`,
  which names the CSS property a reader should not have to know. Somebody who
  knows SwiftUI should be able to guess the call before reading the
  documentation.
- **Its meaning is plain HTML and CSS, stated through SwiftHTML and SwiftCSS.**
  No canvas, no layout engine, no JavaScript measuring text: `lineLimit` is a
  line clamp because that is how a browser limits lines. Where the element,
  attribute, property or value is missing from those packages it is added there
  first — SwiftWebUI never spells a CSS property as a string to get around it.
- **The translation happens once, in `ViewNodeToWebNodeLowerer`.** The modifier
  stores SwiftUI-shaped intent in `ViewModifierNode` (`lineLimit(minimum:maximum:)`),
  and the lowerer is the only place that knows which declarations that takes.
  One SwiftUI modifier is often several declarations that only work together;
  emitting the set is the modifier's job, not the caller's.
- **Match SwiftUI's behaviour, and say where the web cannot.** Where CSS gives a
  different result the modifier keeps SwiftUI's name only if the difference is
  small and documented on the declaration — `lineLimit` sets `display` and
  `overflow`, so a later `.display(_:)` undoes it, and that is written on it. A
  name that would promise behaviour the browser does not deliver is worse than
  an honest CSS-shaped one.
- **Where SwiftUI has no such concept, the API is named for the web one.**
  `objectFit`, `gridTemplateColumns`, `whiteSpace`, `pointerEvents`, `zIndex`
  and `semanticRole` are the web's own ideas and stay under the web's names.
  Inventing a SwiftUI-sounding name for something SwiftUI does not have helps
  nobody guess it.
- **The CSS-named modifiers that exist are not deprecated by this.** Much of
  the current surface (`display`, `flexGrow`, `overflow`, `textOverflow`, …)
  predates this direction and stays as the lower-level layer. When a SwiftUI
  equivalent is added beside one, the SwiftUI name becomes the documented way
  and the CSS-named one remains for what it alone can say.

## Ownership rules

SwiftHTML owns HTML nodes, attributes, escaping, and HTML string rendering. SwiftCSS owns CSS properties, values, declarations, nodes, and CSS string rendering. SwiftWebUI must not duplicate either system.

The shared core owns:

- view declarations and renderer-neutral semantic/layout intent;
- concrete modifiers and compatible SwiftCSS values/declarations;
- reference-backed `State`, closure-backed `Binding`, stable state identity, and action intent;
- the renderer boundary and concrete `ViewNode`.
- concrete `WebNode` body presentation, document metadata, and the single `ViewNodeToWebNodeLowerer` semantic pass.

Localization is split the same way. SwiftLocalization owns keys, typed interpolation
arguments, locale identifiers, catalogs, plural rules, and resolution, and knows nothing
about SwiftWebUI. The shared core owns which views take a localization key (`Text`,
and the titles of `Button` and `Link`), the `locale(_:)`, `localizationCatalog(_:)` and
`localizationResolver(_:)` modifiers, and the moment of resolution: while a view is
lowered to `ViewNode`, from the localization carried in `ViewContext`. `TextNode` and
`WebNode` hold resolved strings only, so neither renderer knows about locales or
catalogs. The localization that text resolves from is deliberately not kept in shared
static storage, so that renders in different locales cannot observe each other. The
effective locale is copied from `ViewContext` into the environment storage while a
composed view is lowered, only so that the view can read it with
`@Environment(LocaleIdentifier.self)`; resolution never reads it back from there.

The static module owns:

- mechanical `WebNode` to concrete SwiftHTML/SwiftCSS lowering;
- `HTMLRenderer`, `RenderedContent`, `RenderedResources`, and `RenderedView`;
- style hashing and resource registries;
- client-state and `RemoteList` generated JavaScript;
- `WebDocument`, `MetaTag`, `WebScript`, and `PreviewExporter`.

`WebDocument` describes a whole document, not only a rendered view wrapped in
markup. It can inline the rendered CSS as a `<style>` block instead of linking it,
force the stylesheet link independently of whether the view produced CSS, carry
verbatim head nodes for anything `MetaTag` cannot express, place body nodes before
and after the rendered view, and write inline `<script>` content — including
`type="module"` and `type="importmap"` — in the head or at the end of the body.

Together those cover the document that has to boot a WebAssembly bundle: a
build-time rendered splash and the runtime's mount point as siblings, styling that
needs no second round trip, and a loader that necessarily runs before any Swift
exists on the page. The loader stays the application's JavaScript; SwiftWebUIStatic
supplies the markup around it.

The runtime proof-of-concept module owns:

- browser-facing `RuntimeResources` and ordered stylesheet installation;
- the application entry point: `App`, `Scene` and `Page`;
- reconciled browser document title and icon updates from shared view metadata;
- installed stylesheet handles retained by the single application root, outside reconciliation;
- browser element lookup and mounting;
- runtime-only mounted nodes and positional paths;
- pure `WebNodeDiffer` patch production;
- mechanical `DOMPatchApplier` DOM mutation and mounted-metadata updates;
- JavaScriptKit DOM materialization and per-element click-handler retention/release;
- moving focus for elements that requested it, after they are in the document;
- per-element scoped key-down handler retention/release;
- per-element drag source and drop destination handlers, with a drop session that
  survives rerenders so a drag in progress is not forgotten;
- the document body's scroll lock, as a counter held by the single mounted root;
- reconciled dialog presentation, and the close handler that writes dismissal back to the view tree;
- enter and exit transition scheduling, and the leaving DOM nodes that outlive their mounted counterparts;
- incremental reconciliation after renderer-neutral state invalidation.

Runtime element declarations stay inline. Named selectors, CSS custom properties,
pseudo-classes, media queries, transitions, and animations belong to app stylesheets.
Application build tooling—not the runtime or `WebNode`—owns filesystem discovery and
recursive copying of CSS and assets into deployable output. Typed SwiftCSS runtime
stylesheet input is deferred because the string/external resource boundary is the
straightforward public API under the selected Wasm SDK.

`RemoteList` remains static-only because its behavior is currently defined by generated fetch/template JavaScript. Binding-backed tabs and `.set` retain core state/action intent; the shared lowerer owns their presentation and the static backend alone serializes client-state metadata and registers JavaScript resources. Runtime client-state mutation actions remain intentionally unsupported, while closure actions drive the current Wasm runtime.

## Extension rules

- New core views and modifiers must lower to concrete `ViewNode`/`ViewModifierNode` data and receive their web meaning only in `ViewNodeToWebNodeLowerer`.
- No Foundation, filesystem, HTML strings, generated JavaScript, or static resource registries may enter the core.
- No dynamic cast may be used for view traversal or style/state discovery.
- Static and runtime renderers consume only `WebNode` and may not reinterpret container kinds, modifiers, font tokens, or other view semantics.
- Shared semantic changes require focused lowerer tests and backend tests where applicable.
- Runtime update behavior must pass through reconciliation and include differ and fake-backend applier tests.
- Runtime stylesheet resources must use `RuntimeResources`; reconciliation must not recreate document-head resources.
- Runtime assets remain application/build resources and must not enter `WebNode` or runtime filesystem logic.
- `WebNode` cannot carry DOM state, and content hashes or child position are not stable semantic identity.
- Keyed reconciliation requires explicit user or domain identity.
- Missing HTML primitives belong in SwiftHTML; missing CSS primitives belong in SwiftCSS.
- Missing localization behaviour (formats, plural rules, catalog features) belongs in SwiftLocalization, which must stay independent of SwiftWebUI. Localized text is resolved during view lowering from `ViewContext`; renderers and `WebNode` must not carry locales or catalogs.
- New public views and modifiers follow SwiftUI's name, labels and overloads where SwiftUI has the concept, and lower to SwiftHTML/SwiftCSS primitives; see "API direction".
- Do not reintroduce SwiftWebUI `Border` or `Shadow` wrappers.
- Public API and architecture changes require README, DocC, and architecture documentation updates.
- Core changes must pass the Swift 6.3.3 Embedded target build.
