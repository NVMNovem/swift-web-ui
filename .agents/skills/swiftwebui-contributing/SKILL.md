---
name: swiftwebui-contributing
description: Change the swift-web-ui package itself — add or change a view, modifier, ViewModifierNode case, ViewNodeToWebNodeLowerer behaviour, static (SwiftWebUIStatic) or runtime (SwiftWebUIRuntime) backend code, or the DocC/README/ARCHITECTURE documentation that goes with it. Use it when a task needs a SwiftWebUI API that doesn't exist yet, or when a CSS property, CSS value or HTML element seems to be missing. It covers which package owns the change, SwiftUI naming, the order of implementation, tests, documentation and the Embedded build.
---

# Extending SwiftWebUI

`AGENTS.md` and `ARCHITECTURE.md` are binding. This skill turns them into a
procedure. To *use* the DSL in views, use the `swiftwebui` skill instead.

## 1. Decide who owns the change. Stop if it isn't SwiftWebUI.

| The change is… | It belongs in | What you do |
|---|---|---|
| A CSS property, CSS value, declaration or CSS rendering | **SwiftCSS** (`NVMNovem/swift-css`) | **Stop.** Report exactly what has to be added (the CSS name, e.g. `TextWrap` / `TextWrapValue.balance`). Don't spell it as a string in SwiftWebUI. |
| An HTML element, attribute, escaping or HTML rendering | **SwiftHTML** (`NVMNovem/swift-html`) | **Stop** and report it, in the same way. |
| Localization keys, plural rules, catalogs, locale resolution | **SwiftLocalization** | It must never depend on SwiftWebUI. |
| A view, a modifier, semantic styling intent, state, binding, action intent, lowering to `WebNode` | **SwiftWebUI** (core, Embedded) | Continue below. |
| Mechanical `WebNode` → SwiftHTML/SwiftCSS, rendered resources, generated JS, `WebDocument`, export | **SwiftWebUIStatic** | |
| Mechanical `WebNode` → DOM, event registration, reconciliation, the browser bridge, runtime stylesheets | **SwiftWebUIRuntime** | |

To check whether SwiftCSS already has the property or value, look at
`.build/checkouts/swift-css/Sources/SwiftCSS/Backend/Models/{Properties,PropertyValues,Values}/`
after `swift package resolve`. You can also clone `https://github.com/NVMNovem/swift-css`.
If you need a newer SwiftCSS, the `from:` version in `Package.swift` has to be raised.

## 2. Name it the way SwiftUI does, and lower it to plain HTML/CSS

- If SwiftUI has the concept, use **SwiftUI's name, argument labels and overloads**.
  For example `lineLimit(_:)` with `Int?`, `ClosedRange`, `PartialRangeFrom`,
  `PartialRangeThrough` and `reservesSpace:`, not `lineClamp`. Someone who knows
  SwiftUI should be able to guess the call.
- If SwiftUI doesn't have it, name it after the web concept (`objectFit`,
  `gridTemplateColumns`, `pointerEvents`). Don't invent a SwiftUI-sounding name.
- If SwiftUI's name would promise behaviour the browser can't deliver, don't
  borrow it. If the difference is small, document it on the declaration.
- If one modifier needs several declarations, it **emits all of them**
  (`lineLimit` emits `display:-webkit-box`, `-webkit-box-orient`,
  `-webkit-line-clamp`, `line-clamp` and `overflow:hidden`). Don't leave
  companions for the caller to remember.
- Don't use JavaScript, measurement or a layout pass to imitate SwiftUI.
- Existing CSS-named modifiers stay. When you add the SwiftUI form beside one,
  document the SwiftUI form as the default.

## 3. Add a modifier, in this order

1. **SwiftCSS has the types.** If not, stop (see step 1).
2. **Intent case** in `Sources/SwiftWebUI/Backend/Models/Modifiers/ViewModifierNode.swift`.
   Store SwiftUI-shaped intent, not declarations. For example
   `case lineLimit(minimum: Int?, maximum: Int?)`, not
   `case webkitLineClamp(Int)`.
3. **Public API** in the matching `Sources/SwiftWebUI/Backend/Extensions/View/View+*.swift`
   (styling goes in `View+Modifiers.swift`). Write it as
   `func x(…) -> ModifiedView<Self> { modified(.x(…)) }` and give it a DocC
   comment that states the SwiftUI equivalent, the lowering, and any browser
   difference or runtime-only limitation.
4. **Lowering** in `Sources/SwiftWebUI/Backend/Models/Rendering/ViewNodeToWebNodeLowerer.swift`,
   which is the **only** place intent becomes declarations or attributes. Build
   declarations from SwiftCSS types: `style(WebkitLineClamp(n).cssDeclaration)`.
   Don't write new `.init(name: "…", value: "…")` string declarations.
5. **Renderers stay mechanical.** Static and runtime consume `WebNode` and must not
   reinterpret modifiers, containers, font tokens or controls. If a backend
   "needs to know" about your modifier, the design is wrong.

## 4. Add a view

- One file per public view in `Sources/SwiftWebUI/Backend/Models/Views/`, with
  the standard header and the real filename.
- A primitive view declares `typealias Body = Never`,
  `var body: Never { fatalError("X primitive body unavailable") }` and
  `func makeViewNode(in context: ViewContext) -> ViewNode`, which returns a concrete
  `ViewNode` (for example `.container(.init(kind: …, children: content.makeViewNode(in: context.content).groupChildren))`).
- A composed view only implements `body`.
- Content is a generic `@ViewBuilder` parameter. There's no `AnyView`, no
  `any View` storage, no type-erased rendering closures, and no dynamic casts.
  (`ViewModifierContent` is the single allowed erasure.)
- Use SwiftUI's initializer shapes where they exist (`init(_ titleKey:)`,
  `init(action:content:)`, `id:` as a closure).

## 5. Hard rules (from AGENTS.md)

- The core stays Embedded-compatible: no Foundation, no filesystem, no HTML
  strings, no generated JavaScript, no static resource registries.
- `WebNode` never holds DOM handles, mounted state, dirty flags, browser objects,
  document-head resources, filesystem state, a locale or a catalog.
- Runtime updates go through reconciliation. New patch behaviour needs
  `WebNodeDiffer` and `DOMPatchApplier` tests.
- Keyed lists need explicit domain identity. Content hashes and child position
  aren't identity.
- Don't reintroduce `SwiftWebUI.Border` / `SwiftWebUI.Shadow` wrappers. Don't
  create SwiftWeb, SwiftMailUI or MailDocument.
- Source layout: keep the `Backend/` hierarchy (no `Core/` folder), one
  declaration per production type, one basename per target, no `* 2.swift` /
  `* copy.swift` names, and the standard header with the real filename.

## 6. Tests (Swift Testing: `import Testing`, `@Test`, `#expect`)

- **Shared lowerer**: `Tests/SwiftWebUITests/SharedWebNodeLowererTests.swift`, or a
  focused file under `Tests/SwiftWebUITests/Backend/…` that mirrors the source
  path. Use `@_spi(Rendering) import SwiftWebUI` and assert the exact
  `WebStyleDeclaration` list:

  ```swift
  // `textWrap` is a hypothetical modifier, shown for the shape of the test.
  @Test func sharedLowererLowersTextWrapBalance() {
      #expect(requireElement(lower(Text("Body").textWrap(.balance)))?.styles == [
          .init(name: "text-wrap", value: "balance"),
      ])
  }
  ```

  Cover every overload, `nil`/empty input, and how it interacts with modifiers
  that set the same property.
- **Static backend**: an `HTMLRenderer().renderView(…)` test of the HTML/CSS output
  when the output shape matters (`Tests/SwiftWebUITests/SwiftWebUITests.swift`).
- **Runtime**: differ + `FakeDOMBackend` applier tests in `Tests/SwiftWebUIRuntimeTests/`
  for anything that patches, registers events or installs resources. New runtime
  resource support also needs packaging and browser validation.

## 7. Documentation is part of done

- A DocC symbol comment on every new public declaration.
- An article in `Sources/SwiftWebUI/SwiftWebUI.docc/`: add the symbol to the
  `## Topics` section of the right article (`Styling.md`, `Layout.md`, `Forms.md`, …)
  and a short example. State runtime-only or static-only behaviour honestly.
- `README.md`: update the example if the recommended API changed. Keep it concise
  and make sure it compiles.
- `ARCHITECTURE.md`: if ownership or the pipeline changed.
- **The skills in `.agents/skills/`**: add the new view or modifier to
  `swiftwebui/references/modifiers.md` or `views.md`, and to the "CSS you were
  about to write" table, so agents use it.

## 8. Verify

```sh
swift build --build-tests && swift test --skip-build
swift test --traits EmbeddedObservation
swift build --target SwiftWebUI --swift-sdk swift-6.3.3-RELEASE_wasm-embedded   # core changes: required
./Scripts/validate-source-layout.sh   # after moves, splits, renames or header changes (if the script exists)
```

If a toolchain or SDK isn't available in your environment, say so explicitly in
your report. Don't claim the build passed.
