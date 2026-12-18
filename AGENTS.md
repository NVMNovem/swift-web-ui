# AI Architecture Rules

Agent skills live in `.agents/skills/`, in the open Agent Skills format (a folder with a `SKILL.md`), so any AI tool can use them. `.claude/skills` is a symlink to the same folder for Claude Code. Whatever tool you are, read the matching skill before writing SwiftWebUI code:

- `swiftwebui/SKILL.md` — writing views and styling with the DSL: which view or modifier to use instead of hand-written CSS, and where SwiftWebUI differs from SwiftUI.
- `swiftwebui-contributing/SKILL.md` — extending the package: ownership, SwiftUI naming, lowering, tests, documentation.

Keep both skills in step with the public API: a new or renamed view or modifier is added to `swiftwebui/references/`.

- SwiftHTML owns HTML nodes, attributes, escaping, and rendering.
- SwiftCSS owns CSS properties, values, declarations, and rendering.
- SwiftLocalization owns localization keys, typed arguments, locale identifiers, catalogs, plural rules, and resolution. It must never depend on SwiftWebUI. SwiftWebUI decides which views take a localization key and resolves them during view lowering from `ViewContext`; do not keep the locale or catalog in shared static storage, and do not put them in `WebNode`.
- SwiftWebUI owns the Embedded-compatible shared View DSL, concrete ViewNode, WebNode, ViewNodeToWebNodeLowerer, modifiers, semantic UI styling, state, binding, and action intent.
- SwiftWebUIStatic owns mechanical WebNode-to-SwiftHTML/SwiftCSS lowering, rendered resources, generated JavaScript, WebDocument, and preview/export helpers.
- SwiftWebUIRuntime owns mechanical WebNode-to-DOM lowering, event registration, invalidation, and the browser bridge.
- Runtime updates must go through the SwiftWebUIRuntime reconciliation pipeline.
- Named CSS rules belong to application stylesheets; element declarations remain inline in runtime rendering.
- Runtime stylesheet resources must use the SwiftWebUIRuntime resource API.
- Static assets remain application/build resources and must be copied by application tooling.
- WebNode must not contain document-head resource or filesystem state.
- Reconciliation must not recreate stylesheet resources.
- New runtime resource support requires unit, packaging, and browser validation.
- WebNode must never contain DOM handles, mounted state, dirty flags, or browser objects.
- New patch behavior requires focused WebNodeDiffer and DOMPatchApplier tests.
- Content hashes are not identity.
- Keyed lists require explicit user or domain identity; child position is not permanent semantic identity.
- New view and modifier semantics must be implemented in ViewNodeToWebNodeLowerer.
- Static and runtime renderers may not duplicate container, modifier, font-token, or control semantics.
- Shared semantic changes require shared-lowerer tests and static/runtime backend tests where applicable.
- Keep the SwiftWebUI core Embedded-compatible: do not add Foundation, filesystem access, HTML strings, generated JavaScript, or static resource registries.
- Do not use dynamic casts for view traversal, state serialization, or style discovery.
- Normal composition must not use AnyView, view existential storage, or type-erased rendering closures. The one exception is `ViewModifierContent`, which SwiftUI's `ViewModifier` shape requires.
- Do not create custom HTML node systems in SwiftWebUI.
- Do not implement CSS rendering directly in SwiftWebUI.
- Do not reintroduce SwiftWebUI.Border or SwiftWebUI.Shadow thin wrappers.
- Do not create SwiftWeb as a separate package unless explicitly requested.
- Do not create SwiftMailUI or MailDocument yet.
- Future SwiftMailUI must not depend on SwiftWebUI.
- Never implement missing CSS properties, CSS values, or CSS rendering logic in SwiftWebUI. If a required CSS feature is missing from SwiftCSS, stop and clearly report what needs to be added to SwiftCSS first.

# API Direction: SwiftUI Outside, HTML and CSS Inside

SwiftWebUI makes building for the web read like SwiftUI. The public API matches SwiftUI; what it lowers to is ordinary HTML and CSS from SwiftHTML and SwiftCSS. See "API direction" in ARCHITECTURE.md.

- Before adding a view or modifier, check whether SwiftUI has the concept. If it does, use SwiftUI's name, argument labels and overloads: `lineLimit(_:)` with `Int?`, `ClosedRange`, `PartialRangeFrom`, `PartialRangeThrough` and `reservesSpace:` — not `lineClamp(_:)`.
- Store SwiftUI-shaped intent in `ViewModifierNode`; translate it to declarations only in `ViewNodeToWebNodeLowerer`.
- Lower to plain HTML and CSS through SwiftHTML and SwiftCSS types. Do not reach for JavaScript, measurement or a custom layout pass to imitate SwiftUI.
- If the HTML element, attribute, CSS property or CSS value is missing, add it to SwiftHTML or SwiftCSS first, under its real HTML/CSS name (`WebkitLineClamp`, `Length.lh`). Those packages mirror the web; only SwiftWebUI mirrors SwiftUI.
- When one SwiftUI modifier needs several declarations to work, the modifier emits all of them. Do not leave companions for the caller to remember.
- Match SwiftUI's behaviour. Where the browser differs, document the difference on the declaration; if the difference is large, do not borrow SwiftUI's name for it.
- Where SwiftUI has no equivalent (`objectFit`, `gridTemplateColumns`, `pointerEvents`), name the API for the web concept. Do not invent SwiftUI-sounding names.
- Existing CSS-named modifiers stay. When adding a SwiftUI equivalent beside one, make the SwiftUI form the documented default and keep the CSS-named one for what only it can express.

# README Example Maintenance

When public API changes add, remove, rename, or significantly improve user-facing SwiftWebUI features, review README.md.
If README.md contains an example, update that example so it reflects the current recommended API.
If README.md does not contain an example, add a small, focused example.
The README example should show the best current way to use SwiftWebUI, but it must stay concise.
Do not showcase every feature.
Prefer one realistic example that demonstrates the core flow: define a View, apply a few common modifiers, render it through WebDocument or PreviewExporter when relevant.
Do not include experimental or placeholder-only APIs unless they are essential to the current recommended usage.
Do not show unsupported dynamic behavior as if it works.
If a feature is static-only, keep the example honest.
After updating README.md, make sure the example compiles or is clearly marked as illustrative if it cannot be compiled directly.

# Documentation Requirements

Any change that:

- adds public API
- changes behavior
- adds a new modifier
- adds a new view
- changes architecture
- changes ownership boundaries

MUST update:

- DocC documentation
- README examples if relevant
- ARCHITECTURE.md if relevant

A pull request or Codex task is considered incomplete if documentation is not updated.

Documentation is part of the Definition of Done.

Core changes must also pass:

```sh
swift build --target SwiftWebUI --swift-sdk swift-6.3.3-RELEASE_wasm-embedded
```

## DocC Validation

Before running direct DocC conversion, generate SwiftWebUI symbol graphs:

```sh
swift package dump-symbol-graph
```

Then pass the generated symbol graph directory to DocC:

```sh
xcrun docc convert Sources/SwiftWebUI/SwiftWebUI.docc \
  --fallback-display-name SwiftWebUI \
  --fallback-bundle-identifier com.novem.swiftwebui \
  --fallback-bundle-version 0.0.1 \
  --additional-symbol-graph-dir .build/arm64-apple-macosx/symbolgraph \
  --output-path /tmp/SwiftWebUI.doccarchive
```

Without `--additional-symbol-graph-dir`, DocC cannot resolve SwiftWebUI core symbols such as `View`, `TabView`, or `Font`. Static-only APIs such as `WebDocument` belong to SwiftWebUIStatic.

# Source Layout Hygiene

- Keep SwiftWebUI source in the established `Backend` hierarchy; do not recreate a flattened `Core` directory.
- Do not add duplicate-safe filenames such as `* 2.swift`, `* 3.swift`, `* copy.swift`, `* new.swift`, `* old.swift`, or `* backup.swift`.
- Keep one authoritative top-level declaration for each production type and one Swift basename per target.
- Every maintained Swift source and test file must retain the standard project header with its actual filename; preserve historical author and creation dates when available.
- Run `./Scripts/validate-source-layout.sh` after source moves, splits, renames, or header changes.
