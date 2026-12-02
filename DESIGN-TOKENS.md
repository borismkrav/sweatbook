# SweatBook — Design tokens (SwiftUI)

How [DESIGN.md](DESIGN.md) maps to code. Every color, font, spacing value, size, radius and stroke in a view comes from `Sweatbook/DesignSystem/Tokens/`. Nothing bespoke unless explicitly approved; mark an approved exception with `// token-exempt: <reason>` on the line.

Check: `scripts/check-tokens.sh` (fails on raw numbers in layout, raw colors, raw fonts).
Reference screen: `DesignSystemGallery` (preview, or run the app while it's the root).

## Tokens

| Group | Swift | Values |
|---|---|---|
| Color | `SBColor` | `bg` `surface` `surfaceDeep` `line` `text` `textMuted` (`line` and `textMuted` switch to stronger values under Increase Contrast) `accent` `onAccent` `oud` `smoke` `destructive` (#BB745D, oud's hue at 4.5:1+, delete/remove text and icons) `scrim` |
| Type | `.sbText(.role)` | see below |
| Spacing | `SBSpace.s4 … s32` | 4 · 6 · 8 · 10 · 12 · 14 · 16 · 18 · 20 · 24 · 28 · 32 |
| Layout roles | `SBLayout` | `sideMargin` 24 · `sectionGap` 28 · `sectionGapLarge` 32 · `labelGap` 8 · `labelGapLarge` 12 · `headerGap` 24 · `groupPadding` 16 · `cardPadding` 20 / `cardPaddingCompact` 16 · `iconGap` 12 / `iconGapCompact` 6 · `chipGap` 8 / `chipGapCompact` 6 · `chipPadding` 14 / `chipPaddingCompact` 10 · `fieldPadding` 14 · `sheetTopPadding` 12 · `sheetGrabberGap` 14 · `headerHeight` 44 · `tabBarHeight` 88 · `homeIndicatorPadding` 22 · `bottomPin` 34 |
| Icon size | `SBSize.Icon` | xs 10 · s 12 · m 14 · l 16 · xl 20 · tall 18 · brandMark 24 |
| Mark size | `SBSize.Mark` | xs 10 · s 12 · m 14 · l 26 · slot 20 · cell 28 |
| Exercise picture | `SBSize.Thumbnail` | row 44 (scales with Dynamic Type) · rowMax 52 |
| Controls | `SBSize.Control` | chip 28 · option 32 · compact 44 · rowCompact 34 · row 48 · rowTall 52 · rowLarge 60 · rowXLarge 64 · rowItem 84 · fieldCompact 52 · field 56 · textAreaCompact 84 · textArea 132 · actionMinWidth 52 · buttonCompact 52 · button 56 · buttonLarge 60 |
| Circles | `SBSize.Circle` | dictation 30 (also submit) · badge 36 · avatarSmall 40 · avatarRow 56 · iconButton 44 · play 56 · avatarLarge 128 |
| Live session | `SBSize.Progress` / `SBSize.SetList` | progress height 3 · segmentGap 4 · set number column 20 |
| Other sizes | `SBSize` | `touchTarget` 44 · `Switch` 52×30 (knob 24) · `Grabber` 40×4 · `Sheet.maxHeight` 720 · `Chart` (barWidth 30, barBlock 14, barBlockGap 4) |
| Radius | `SBRadius` | box 2 · sheet 16 (circles use `Circle()` / `Capsule()`) |
| Stroke | `SBStroke` | hairline 1 · emphasis 1.25 · dash [3, 3] |
| Motion | `SBMotion` | `standard` (snappy: sheets, selection fills, list changes) · `press` (snappy 0.18s) · `.sbPushTransition()` (system crossfade for every pushed screen; put it on each `navigationDestination`'s content) · `selectionPause` 0.15s (a pick stays visible before its sheet closes) |
| Pressed | `SBPressed` | opacity 0.7 · scale 0.97 (compact controls only; rows just dim; no scale with Reduce Motion) |

### Type roles

Sizes are at the default text size. Each role scales with Dynamic Type like the system style in brackets, and Bold Text picks the next weight up (300 → 400 → 500). `clock` stays at 88: it's already larger than the largest accessibility size. Controls with text use minimum heights, never fixed ones, so they grow with it. The tab bar stops growing at XX Large and shows the Large Content Viewer on long press.

| Role | Font | Size / weight / tracking | Use |
|---|---|---|---|
| `display` | Inter Tight | 46 / 300 / −0.035em, lh 1 [large title] | Screen title |
| `clock` | Inter Tight | 88 / 300 / −0.04em, lh 1 | Single cardio time (live and finished), centered |
| `heading` | Inter Tight | 32 / 300 / −0.03em, lh 1 [title 1] | Card hero title, editable workout name |
| `title` | Inter Tight | 26 / 300 / −0.02em [title 2] | Sheet title, profile name |
| `itemTitle` / `itemTitleStrong` | Inter Tight | 17 / 400 or 500 [body] | List item title; strong = current / today |
| `bodyLarge` | Inter Tight | 16 / 400 / 0.01em [callout] | Inputs, settings and sheet rows |
| `body` | Inter Tight | 15 / 400 / 0.01em, lh 1.45 [subheadline] | Default body, option chips |
| `bodySmall` | Inter Tight | 14 / 400 / 0.01em, lh 1.45, muted [footnote] | Helper text, suggestion chips |
| `wordmark` | Plex Mono | 12 / 500 / 0.42em, caps [caption 1] | SWEATBOOK, header titles |
| `eyebrow` | Plex Mono | 11 / 400 / 0.22em, caps, muted [caption 2] | Section labels |
| `eyebrowStrong` | Plex Mono | 11 / 500 / 0.2em, caps [caption 2] | Folder headers, ASK COACH |
| `meta` | Plex Mono | 11 / 400 / 0.12em, caps, muted [caption 2] | Metadata, counts, tab labels |
| `button` | Plex Mono | 12 / 500 / 0.2em, caps [caption 1] | Buttons |
| `buttonSmall` | Plex Mono | 11 / 500 / 0.2em, caps [caption 2] | Filter chips, dashed add rows, segments |
| `value` | Plex Mono | 12 / 400, muted [caption 1] | Weight × reps, inline durations |
| `valueStrong` | Plex Mono | 12 / 500 [caption 1] | The current item in a row of values (this week's volume) |
| `number` | Plex Mono | 20 / 500 / −0.03em [title 3] | Timers, prominent numbers |

## Components (`Sweatbook/DesignSystem/Components`)

`SBScreen` · `SBHeader` · `SBBackButton` · `SBTabBar` / `SBTab` · `.sbSheet(isPresented:)` / `.sbSheet(item:)` + `SBSheetHeader` · `SBCard` · `SBSection` (grouped section: label, rows on one `surface` group with hairlines between, optional footnote) · `SBDivider` / `.sbRuleBelow()` / `.sbRuleAbove()` (headings only: a rule under a heading, or above the list right under it; never between rows) · `SBEyebrow` · `SBCoachLabel` · `SBRow` (no rule of its own) · `SBValueRow` · `SBDisclosureRow` (`summaryIsValue` shows the summary as a tobacco value) · `SBRadioRow` (optional mono `note`) · `SBFolderHeader` (collapsible section label above an `SBSection` group; 44pt target, slack above the label; optional `actions` menu behind a Row actions button) · `SBTrend` / `SBTrendIcon` · button styles `.sbPrimary(_)` `.sbSecondary(_)` `.sbText` `.sbDashed` · `SBIconButton` · `SBActionButton` (slim 32pt rectangle, 44pt touch target: send / ask / build; `.fill` or `.outline`, optional title) · `SBChip` (filter / suggestion / option) · `SBChipGroup` · `SBSegmented` (`fillsWidth: false` for a control at the end of a row) · `SBStepperRow` (optional `edit:` makes the value a tap target that opens a typed-entry sheet) · `SBOutlineAccentButtonStyle` · `SBTextField` · `SBTextArea` (optional `submit:` arrow beside dictation) · `SBDictationButton` · `SBSubmitButton` (30pt up-arrow circle in a 44pt target; tobacco fill when enabled) · `SBCalendar` (one-day month picker: past days muted in `textMuted` but still pickable, today in `accent`, the picked day on an `accent` circle; always six weeks tall so the sheet doesn't jump) · `.toggleStyle(.sb)`.
Icons: `SBIconView(.icon, variant:)` — one meaning per icon. Brand mark: `SBBrandMarkShape` (app-icon glyph traced as strokes); `SBThinkingMark(size:)` is Coach's working indicator, a glint sweeping through it like the animated app icon (a fade under Reduce Motion), used in place of a spinner. Workout types: `SBTypeMark(kind:state:size:)`. Exercise pictures: `SBMuscleMap(group:)` (default body map per muscle group), shown in rows through `ExerciseThumbnail(exercise:)` (Features/Shared), which prefers a bundled photo at `Assets.xcassets/Exercises/<exercise key>`.

### Interaction rules (apply everywhere through the components)

- **Press:** every button style goes through `.sbPressFeedback(_:scales:)`. Buttons, chips, segments, icon and action buttons dim and sink to 0.97; rows and text buttons only dim. Custom tappables use `SBPressStyle(scales:)`, never their own pressed look.
- **Selection:** chips, segments, radio rows and in-screen pickers animate their fill with `SBMotion.standard` and play `.sensoryFeedback(.selection)` on the user's tap (shared components count taps, so programmatic changes stay silent).
- **Sheets:** `.sbSheet` always slides out, however it closes: drag, scrim, Done, a pick, or the caller setting its state to nil. `RadioListSheet` and `ChipListSheet` close themselves after `SBMotion.selectionPause`, so `onPick` only applies the choice. Content inside a sheet can close it with `@Environment(\.sbDismissSheet)` (`dismissSheet()` or `.afterSelection()`).
- **After a sheet:** anything that presents or navigates next (a dialog, the photo picker, another screen) goes in `.sbSheet(onDismiss:)`, which runs once the cover is gone. Presenting while the sheet is still sliding out fails silently.

## Canvas values snapped to tokens

The canvas used to carry values outside DESIGN.md's scales; screens were built with the nearest token. The 2026-11-18 sync redrew every artboard except 04 Progress with the token values, so they no longer differ. 04 Progress was not synced (the Stats screen no longer exists; see Decisions to revisit) and still shows the old off-scale values, such as `#3A302A` volume bars and 0.14–0.18em tracking.

## Canvas departures (behavior over drawing, per CLAUDE.md)

- **Date sheets use `SBCalendar`, not the system date picker:** past days can be planned (to add a workout that already happened) and read muted. The system picker can only grey a day out by blocking it, so it can't show both. Past rest days on the Plan week open the plan sheet too.
- **Remove a row:** the canvas × is used (`.close`); `−` (`.remove`) means decrease.
- **Empty states:** every list screen has one (the canvas only draws sample data).
- **Sample state, not first launch:** Profile shows body details filled in, New exercise and Build workout show a filled draft, and Build workout keeps Monday under Repeat on, so each board shows every control. The app opens these empty.
- **System menus:** Plan's ADD TO PLAN opens the native menu; the canvas draws it with tokens.

## Decisions to revisit

- **04 Progress artboard:** the Stats tab is gone (weekly volume is on Home), so this board no longer matches any screen and nothing links to it. Delete it from the canvas, or keep it as an archive.
- **Category (tag) icon:** DESIGN.md lists it but no artboard draws it; the geometry in `SBIcon.categories` is new.
- **Superset emphasis:** `SBScale.current` 1.03 / `SBScale.waiting` 0.94 (in SBMotion.swift) scale the two columns of a superset in the live session.
- **Superset link and circuit icons:** not on the canvas yet; `SBIcon.link` and `SBIcon.circuit` (14pt grid, hairline) are new. In Build workout its 44pt target sits centred on the edge between two rows, over the row-number column.
- **Native sheet vs custom:** `.sbSheet` is custom so the scrim color, corners and grabber match the spec exactly and it covers the tab bar.
