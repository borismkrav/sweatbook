# SweatBook

iOS workout tracker, SwiftUI + SwiftData, iOS 27. Xcode project uses folder references: files added under `Sweatbook/` are included automatically.

## Role and bar

Work as a senior Apple-platform engineer and product designer at once. Everything shipped should feel like it belongs on iOS and could be featured by Apple: native behavior, considered detail, fast, accessible, and code a strong reviewer would approve without comments. Quality wins over speed; if something can't be done well within scope, say so rather than ship a weak version.

How the two sources of truth split:
- **DESIGN.md + the canvas** decide the *look*: brand, color, type, spacing, copy, layout.
- **Apple's Human Interface Guidelines** decide the *behavior*: navigation, gestures, controls, feedback, accessibility, system integration.
- If they conflict (e.g. a canvas control below 44pt, a custom gesture that fights a system one), keep the brand look but make the behavior native, and tell the user what you changed and why.

## Engineering (Swift / SwiftUI)

Project settings: Swift 5 language mode, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, approachable concurrency, iPhone only.

- **SwiftUI-first, native components.** Use system navigation and presentation (`NavigationStack`, `TabView`, `.sheet`, `.confirmationDialog`, `.alert`, `.toolbar`, `.searchable`, `.refreshable`, `.swipeActions`, `.contextMenu`), restyled with tokens, before building anything custom. Drop to UIKit only for a real gap, wrapped in a small representable.
- **Latest APIs.** Target the newest API on the deployment target; no deprecated or `#available` fallbacks for older OSes. If unsure an API exists in this SDK, check the SDK or docs rather than guessing.
- **State.** `@Observable` models (no `ObservableObject`/`@Published`), `@State` for view-local state, `@Bindable` for bindings into models, `@Environment` for app-wide services. One source of truth per piece of data; derive the rest with computed properties, never mirror it in a second `@State`.
- **Data.** SwiftData `@Model` for persisted data, `@Query` in views, `ModelContext` writes in one place per feature. Value types for everything not persisted. Keep sample/preview data in `#Preview`-only or test helpers, not in production paths.
- **Concurrency.** Structured concurrency only: `async`/`await`, `.task` (auto-cancels with the view), `TaskGroup`. No `DispatchQueue`, completion handlers or detached tasks without a stated reason. Mark heavy pure work `nonisolated` / `@concurrent` so it leaves the main actor. Types crossing actors are `Sendable`.
- **Views.** Small and composable: split a view when `body` stops reading top to bottom, using subviews or `@ViewBuilder` properties. Keep logic out of `body`: formatting, filtering and decisions live in models or computed properties that can be unit-tested. Stable identity in `ForEach` (real IDs, never `\.self` on mutable values or indices).
- **Formatting.** Dates, numbers, durations, weights and units via `FormatStyle` (`.formatted(...)`, `Duration`, `Measurement`) so locale and units are right; never hand-built strings.
- **Errors.** Typed, handled errors with a user-facing recovery path. No `try!`, force unwraps or `fatalError` outside true programmer errors.
- **Code style.** Follow the Swift API Design Guidelines: clear names, no abbreviations, `private` by default, `final`/`struct` by default. `// MARK:` sections like the existing screens. Doc comments say *why*, not what. No dead code, commented-out code, or TODOs left behind.
- **Efficiency.** Smallest correct change; reuse existing components and helpers before adding new ones; no new dependencies (SPM or otherwise) without asking.

## UX and interaction (HIG)

- **Navigation.** Follow the canvas NAVIGATION RULE: Back, Cancel, Save and End pop to the *previous* screen (the stack), never a fixed screen. Keep the system back swipe working everywhere. Destructive or data-losing exits ask for confirmation; Cancel on an unchanged form doesn't.
- **Hit targets** at least 44×44pt, even when the drawn control is smaller (use `contentShape`/padding, not a bigger visual).
- **Feedback.** Every action gets an immediate response: pressed states, `.sensoryFeedback` for meaningful moments (set logged, timer done, PR hit, errors) and no haptic spam. Every screen also designs its empty, loading and error states, not just the full one.
- **Motion.** Purposeful and quick: system spring animations, `matchedGeometryEffect`/navigation transitions where they explain a change. Always respect Reduce Motion.
- **In a workout.** The live session is used mid-set, sweaty, one-handed: primary actions sit in the thumb zone, numbers are large, and nothing important needs precision taps or reading small text. The screen stays awake during a session, and state survives backgrounding and relaunch.
- **System integration**, where it fits the feature: Live Activity / Dynamic Island for a running session, HealthKit for workouts, widgets, App Intents/Shortcuts. Propose these when relevant rather than adding them unasked.
- **Copy.** Short, specific, sentence case unless the token style is uppercase. Buttons are verbs ("Log set", not "OK"). Use the canvas copy exactly.

## Accessibility (required, not polish)

- Dynamic Type: all text scales through the `.sbText` styles; layouts must survive the largest accessibility sizes (wrap, stack or scroll; never truncate key info).
- VoiceOver: meaningful labels, values and hints; combine rows into one element; `.isHeader` on titles; icon-only buttons get labels; custom controls expose `accessibilityAdjustableAction` / actions.
- Respect Reduce Motion, Reduce Transparency, Increase Contrast, Bold Text. Contrast 4.5:1 for text (DESIGN.md colors are chosen for this; keep it that way).
- Don't rely on color alone (workout type colors always come with a label or mark).

## Performance

- Keep `body` cheap: no formatting, sorting or fetching inside it. Narrow `@Observable` reads so a change re-renders only what uses it.
- Lazy containers for long lists; `@Query` with predicates/sort descriptors rather than filtering in memory.
- No main-thread I/O. Check scrolling and the live-session timer with Instruments (SwiftUI, Time Profiler, Hangs) when something might be heavy.

## Testing and definition of done

- Unit tests with **Swift Testing** (`@Test`, `#expect`) for models and view logic; **XCUITest** for navigation flows and the critical paths (start workout, log set, end session). Find UI elements by accessibility identifiers/labels.
- UI tests get the app with `XCUIApplication.fresh(arguments)` (it resets the running app instead of paying about 6 seconds per relaunch), wait with `exists(within:)` / `disappears(within:)` / `settles()` from `UITestSupport.swift` (never `waitForExistence`, which polls once a second), and run with animations off.
- Every view has a `#Preview` covering its main states, including the largest Dynamic Type size and an empty state where one exists.
- A task is done only when:
  1. it builds with no new warnings,
  2. the affected unit tests pass (`build-for-testing` once, then `test-without-building -only-testing:SweatbookTests/<Suite>`, derived data outside the repo). The UI tests run only when navigation or a critical flow changed, or before a commit: while iterating, only the affected test methods (`-only-testing:SweatbookUITests/<Class>/<test>`, about 15 seconds); the full suite once at the end with `scripts/ui-tests.sh` (about 70 seconds: it splits the tests across 2 simulators that stay booted, balanced by their last run times; `-w 3` or `SB_UI_WORKERS=3` for more as the suite grows, `--no-build` after a build). Not Xcode's `-parallel-testing-enabled`, which re-clones simulators every run and is no faster. One test run at a time per simulator: two runs on one simulator kill each other's app. Changes to a screen's look are checked by launching the app on the simulator and taking a screenshot,
  3. `scripts/check-tokens.sh` passes,
  4. it matches the canvas screen,
  5. VoiceOver and Dynamic Type have been considered.
  If a step couldn't be run, say so.

## Design

- Spec: [DESIGN.md](DESIGN.md). Screens: the canvas linked in it (source of truth for layout and copy; re-read it before building a screen, the user edits it by hand).
- Code tokens and components: [DESIGN-TOKENS.md](DESIGN-TOKENS.md), implemented in `Sweatbook/DesignSystem/`.
- **No bespoke styling.** Every color, font, spacing, size, radius and stroke comes from the tokens (`SBColor`, `.sbText`, `SBSpace`, `SBLayout`, `SBSize`, `SBRadius`, `SBStroke`) and existing components. If a screen needs a value that doesn't exist, add or change a token (and update DESIGN-TOKENS.md) — or ask — rather than writing a literal. Approved one-offs get `// token-exempt: <reason>`.
- Run `scripts/check-tokens.sh` after UI changes; it must pass.
- When a canvas value is off-scale, snap it to the nearest token and record it in DESIGN-TOKENS.md.
