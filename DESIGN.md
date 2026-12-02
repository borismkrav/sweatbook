# SweatBook — Design Rules
 
Default reference for every SweatBook screen. Follow these unless the user asks otherwise.
 
Canvas (source of truth for screens): https://claude.ai/artifact/Pozd16Rnnqe9FxtfXaNjUz
Read the current files there before editing; the user also edits by hand.
 
---
 
## 1. Character
 
- Dark, masculine, modern minimal. Mood: tobacco, oud, smoke.
- Calm and spacious. Never cluttered or compressed — when in doubt, remove or move to a pop-up.
- Geometric, art-school restraint: thin lines, few elements, one accent.
- No gradients (except a pie/progress fill), no emoji, no decorative noise.
## 2. Color tokens
 
| Token | Hex | Use |
|---|---|---|
| `bg` | `#120F0D` | Screen background, tab bar |
| `surface` | `#1B1714` | Cards, highlighted rows, bottom sheets |
| `surface-deep` | `#2A1812` | Decorative oud fills, inactive pie/progress track |
| `line` | `#2E2823` | Borders, dividers, outlines of inactive controls (`#776F65` under Increase Contrast) |
| `text` | `#E4D9C8` | Primary text (parchment) |
| `text-muted` | `#94897A` | Labels, secondary text, inactive icons (passes 4.5:1 on `bg`; `#ACA191` under Increase Contrast) |
| `accent` (tobacco) | `#A8763E` | Primary buttons, active states, selection, Strength |
| `on-accent` | `#120F0D` | Text/icons on tobacco fills |
| `oud` | `#7A4433` | Cardio (shapes) |
| `destructive` | `#BB745D` | Delete/remove action text and icons (oud's hue, lightened to pass 4.5:1) |
| `smoke` | `#6B655E` | Mobility (shapes only, never text) |
| `scrim` | `rgba(8, 6, 5, 0.72)` | Behind bottom sheets |
 
Rules: one accent (tobacco). `oud` and `smoke` are only for workout-type shapes; delete/remove actions use `destructive`, oud's hue lifted to 4.9:1 on `surface` and 5.3:1 on `bg`. Never put body text in accent on `surface` below 14px.
 
## 3. Typography
 
Fonts (Google Fonts): **Inter Tight** 300 / 400 / 500 and **IBM Plex Mono** 400 / 500.
 
| Role | Font | Size | Weight | Tracking |
|---|---|---|---|---|
| Display / screen title | Inter Tight | 44–46px | 300 | -0.035em, line-height 1 |
| Sheet title | Inter Tight | 26px | 300 | -0.02em |
| Item title | Inter Tight | 16–20px | 400 (500 for current/today) | 0 |
| Body | Inter Tight | 14–16px | 400 | 0.01em |
| Label / eyebrow | IBM Plex Mono | 11px | 400–500 | 0.16–0.22em, UPPERCASE |
| Wordmark | IBM Plex Mono | 12px | 500 | 0.42em, "SWEATBOOK" |
| Numbers / timers | IBM Plex Mono | 13–36px | 400–500 | -0.03em at large sizes |
| Buttons | IBM Plex Mono | 11–12px | 500 | 0.18–0.2em, UPPERCASE |
 
Never go below 11px.
 
## 4. Spacing & layout
 
- Device frame: iPhone 390 × 844. Content starts 60px from top (safe area); no fake status bar.
- Side margin: 24px.
- Spacing scale: 4 · 6 · 8 · 10 · 12 · 14 · 16 · 18 · 20 · 24 · 28 · 32.
- Section gap: 28–32px. Label → content: 8–12px.
- Header row: 44px tall.
- Bottom tab bar: 88px tall (incl. 22px home-indicator padding), fixed.
- Primary action bar (e.g. Log set): pinned 34px from bottom.
- Content that can exceed the screen scrolls inside its area; never crowd it.
- **Grouped sections (settings-style lists).** A section is a mono label, then its rows together on one `surface` group with a 1px `line` hairline between rows, then an optional footnote. Label → group: 8px. Section → section: 32px, so a label always reads as belonging to the rows under it. Rows are inset 16px inside the group; the label and footnote sit flush with the group edge, in line with screen titles and field labels. Used for every list on a screen (Settings, Plan, Coach, Home, Workouts, Exercises, Equipment, the editors). Lists inside a card or bottom sheet, which already sit on `surface`, keep one rule under their heading and no row dividers.
- **No visible scroll bars.** Scroll areas hide them in mockups (`*{scrollbar-width:none} *::-webkit-scrollbar{display:none}` in the artboard's helmet). In the native app, use only iOS's default transient indicator (thin, appears while scrolling, fades out), or hide it entirely (`showsIndicators: false`).
## 5. Shape tokens
 
| Token | Value |
|---|---|
| Box radius | **2px** on every rectangle: cards, inputs, buttons, chips, segmented controls, SVG rects |
| Circle buttons | 50% (44px icon buttons, 56–64px play/start) |
| Bottom sheet | 16px top corners only |
| Grabber | 40 × 4px, radius 2px, `line` |
| Border width | 1px (`line`); dashed 1px for "add" / placeholder actions |
 
## 6. Controls
 
- Touch targets ≥ 44px, even when the visible element is smaller (e.g. 30px dictation circle inside a 44px button).
- Inputs: 46–56px tall, 1px `line` border, transparent or `bg` fill, 15–16px text.
- Primary button: tobacco fill, `on-accent` text, 52–60px tall.
- Secondary button: 1px `line` outline, `text` color.
- Selected chip / segment: tobacco fill + `on-accent` text. Unselected: no outline, just `text-muted` text.
- Switches: 48–52 × 28–30px pill; on = tobacco track, off = outline track.
- Selections with more than ~4 options open a **bottom sheet list** (radio list, check on the selected item). **No horizontal scrolling rows** for choices.
## 7. Iconography — one meaning per icon
 
Thin line icons (1–1.25px stroke), 14–16px, geometric. **Never use the same icon for two different things.**
 
Reserved workout-type shapes (used nowhere else):
 
| Meaning | Shape | Color |
|---|---|---|
| Strength | Square | tobacco |
| Cardio | Circle | oud |
| Mobility | Triangle | smoke |
| Rest | Horizontal line | `text-muted` |
 
States: filled = done · outlined = planned · outlined square with inner filled square = today.
 
Other icons:
 
| Meaning | Icon |
|---|---|
| Home (tab) | House: pitched roof over a body with a door |
| Plan (tab) | Calendar page with binding tabs |
| Coach (tab) | Ring with center dot (outline; filled tobacco when active) |
| Settings (tab) | Three sliders |
| Coach (AI, in-screen) | Ring with center dot |
| Exercises | Dumbbell |
| Workouts | Stacked layers |
| Equipment | Hexagon with center dot |
| Categories | Tag |
| Folder | Folder outline with tab (tobacco stroke) |
| Row actions | Three horizontal dots (`text-muted`) |
| More than last time | Line arrow up (tobacco) |
| Same as last time | Equals sign (`text-muted`) |
| Less than last time | Line arrow down (`text`) |
| Superset link | Two overlapping chain links on the diagonal (tobacco when linked, `text-muted` when it can link) |
| Circuit | Ring with three stations on it (tobacco) |
| Dictation | Microphone |
| Submit prompt | Line arrow up in a 30px circle (tobacco fill when enabled) |
| Add | Plus |
| Done | Check |
| Take photo / change photo | Camera: body with top bump and round lens |
| Photo library | Rounded frame with a mountain-line horizon |
| Remove / delete | Trash can outline (`text-muted`) |
 
Active tab = tobacco fill; inactive = `text-muted` outline.

**Exercise picture.** Every exercise row (library, picker, live session list, Add exercise, Up next) leads with a 44px square picture (radius 2px, `bg` fill), 12–14px before the name and subtext, like artwork in a system list. Row separators inset to the text, past the picture. A built-in exercise's own photo replaces the default once added to the asset catalog as `Exercises/<exercise key>`. The default is a flat geometric body map: the figure in `line`, the worked muscle group filled in its workout-type color (tobacco for muscles; whole figure in oud for Cardio, smoke for Mobility). Back muscles (traps, rear delts, upper back, lats, lower back, triceps, glutes, hamstrings, calves) show the figure from behind. No muscle group → Exercises dumbbell in `text-muted`. Decorative for VoiceOver; the row's text names the exercise.
 
## 8. Navigation
 
- Bottom tab bar, 4 tabs: Home · Plan · Coach · Settings. There is no Log tab or separate Stats tab.
- Home (01): "Today" title (no eyebrow above it), the day's workout cards, then weekly volume (formerly Stats). There is no month calendar on Home; the month view lives in Plan. A done card opens its finished session. Workout cards have no eyebrow; their subtext is the shared workout subtext (see Plan). Building a workout with Coach happens in the Coach tab, not on Home.
- Plan (02): tapping a rest day opens "Plan a workout": the saved workouts, then BUILD A NEW WORKOUT and ADD A SINGLE EXERCISE (dashed rows). The pinned dashed ADD TO PLAN opens a menu: New workout · Single exercise. A single exercise (a run, the elliptical) is picked from the library ("Plan an exercise") and planned on the tapped day, or on a date chosen next; its row shows its type instead of an exercise count ("Cardio", "Strength"), and once done what was done: the time for cardio ("Cardio · 32:15"), the sets logged otherwise ("Strength · 3 sets"); nothing more until then. Workout subtext is the same on every screen that lists one (Home cards, Plan rows, Workouts, the workout pickers): type, then the exercise count for a workout ("Strength · 6 exercises"), or the single-exercise line above. Plan rows add the workout's folder last ("Strength · 6 exercises · Gym days"), and the "Plan a workout" list shows it on its own third line under the subtext, since they mix every folder; nothing is added for No folder or a single exercise. It is a one-off: not in saved workouts, and removing it from its day deletes it.
- The live session (03) is not a tab. It is entered by pressing Start / Play on Home, tapping a workout row on Plan (a done row opens its finished session to review instead), or START on a Coach workout draft. It keeps the tab bar, and its header has only Back on the left (nothing on the right): Back and the tabs leave the session running (Home shows Resume workout). Every session screen (any workout, a single exercise of any type, live or done) ends with one red text action under the primary button, in the same place: END WORKOUT while live (asks to finish, even early, or discard it), DELETE WORKOUT once done. A done session shows its total time with no date. Opening it doesn't start the clock: BEGIN does. Leaving a session that was never begun and has nothing logged keeps nothing and asks nothing. An exercise added mid-session is added to the workout too, without asking.
- Sub-screens (library, editors, Coach session, Profile) also hide the tab bar.
- **Back, Cancel, Save and End always return to the previous screen** (iOS navigation stack), never a fixed screen.
- Secondary detail opens as a bottom sheet over the current screen rather than a new page where possible.
## 9. Coach (AI agent) patterns
 
- Marked with the Coach icon and a mono label (e.g. "ASK COACH").
- Input = text field + dictation button. Prompt boxes (Coach tab, Build workout) put the mic and a submit arrow at the lower right, mic first; both are 30px circles in 44px targets, and the arrow fills tobacco once there is text.
- Replies say in one line what they're based on, in the reply text itself (e.g. "Based on 9 sessions since 2 Nov."). Refining is a follow-up message; a workout draft offers save and start.
- Coach tab (12): prompt box with dictation and the submit arrow, the month's token usage, then History grouped Today / This week / Earlier under collapsible group headers. Each row: title, kind (workout, question, plan), message count, date.
- Coach draft (10): OPEN DRAFT on a draft card opens it as a bottom sheet over the session (eyebrow COACH DRAFT, the exercises, SAVE TO PLAN and START).
- Coach session (13): chat thread. User messages right-aligned on `surface` boxes; Coach replies left-aligned under a Coach label. Workout drafts appear as a card inside the reply with OPEN DRAFT and START. Reply bar pinned to the bottom.
## 10. Content
 
- No lorem ipsum. Sample data must be plausible and consistent across screens (e.g. Lower body today, 6 exercises, 52 min).
- Units: kg by default (kg/lb setting exists).
- Labels short and uppercase in mono; titles sentence case.
## 11. Folders (grouped lists)
 
Used on 11 Workouts; reuse the same pattern for any list grouped by user-made folders.
 
- A folder is a collapsible grouped section (§4), like an iOS list section header: the header sits above the `surface` group as its label, flush with the group edge, 8px above the rows. Header: Folder icon, name as a mono label (11px, 500, 0.2em, uppercase), item count in `text-muted`, chevron (down = open, right = closed); the whole strip is a 44px tap target that toggles. Collapsed, only the header shows.
- A folder header ends with a Row actions button (44px) that opens a menu: Rename (the name sheet, with a "SAVE" button) and Delete folder (asks first; its workouts move to No folder). Long press on the header opens the same menu.
- Items without a folder sit in a last section labelled "NO FOLDER" (no icon); it hides when empty.
- An empty open folder shows one muted mono line ("EMPTY · MOVE A WORKOUT HERE").
- Type filters apply inside folders; folders with no match hide while a filter is on.
- Each item row ends with a Row actions button (44px) that opens a "Move to folder" bottom sheet: radio list of folders plus "No folder", check on the current one, dashed "NEW FOLDER" row below.
- "NEW WORKOUT" is a dashed row at the end of the list, directly above "NEW FOLDER"; the header has no add button.
- "NEW FOLDER" (dashed row at the end of the list, and inside the move sheet) opens a sheet with a name input and a "CREATE FOLDER" primary button.
- Sample folders: Gym days (Upper Push, Lower Body) · Running (Tempo Run, Easy Run) · no folder: Mobility Flow.
## 12. Last-time comparison (03 Live session)
 
- The set list sits right under the exercise name, with no header or rule. The exercise name has no target line under it, and last time's values are not shown (how to show history is still to be designed).
- Every set row shows today's weight × reps, with no comparison indicator.
- The current set is marked by its tobacco number and larger text.
- Sample: Back Squat last time 80 × 8, 85 × 5, 87.5 × 5, 87.5 × 5.
## 12a. Timers and set count (03 Live session)

- Under the header: a stopwatch row, "WORKOUT" (mono label) and the elapsed time (mono 20px; `text-muted` until it runs), with an outline-accent button on the right: BEGIN, then PAUSE / RESUME. It counts only while running, like a stopwatch. Logging a set begins it if BEGIN was skipped.
- Above the up-next card, between rests: − length + and an outline-accent REST button (15 s steps, No rest–10:00). The length starts at the exercise's rest; once changed it holds for the rest of the session. While resting the row becomes the countdown with progress line and CANCEL. Rest still starts by itself after each logged set, at the chosen length.
- Below the set rows: ADD SET (tobacco, left) and REMOVE SET (`text-muted`, right). REMOVE SET takes away the last upcoming set for this session only (the workout's target is unchanged) and hides when no upcoming set is left. Logged sets are deleted from their edit sheet or their context menu.
- Every − value + control can be typed: tapping the value opens a number sheet titled for the value ("Weight", "Reps", "Time", "Distance", "Rest", "Sets"), with the exercise name as eyebrow and CANCEL top right. The current value sits in a large field (with its unit for weight and distance), already selected so the first key replaces it, and SET WEIGHT / SET REPS / SET TIME… sits above the keypad. Weight: decimal pad, one decimal place, up to four digits. Distance: decimal pad, two decimal places. Reps and sets: number pad. Times (time, rest): number pad, digits fill from the right like a timer (4·5·0·0 reads 45:00), up to 99:59:59. Empty reads "ENTER A …"; a value out of range holds the button, which reads "BETWEEN 0:00 AND 10:00" (rest) or "BETWEEN 1 AND 50" (sets).
- This applies in the live session (the steppers and the rest length), in a logged set's edit sheet (eyebrow "EXERCISE · SET N"; SET or CANCEL return to the edit sheet), and in a workout's Targets sheet (SET or CANCEL return to the targets, keeping unsaved changes).

## 12b. Single cardio exercise (03 Live session)

- A cardio workout of one exercise (a run, the elliptical) is one continuous effort, not sets. The screen shows the exercise name, then, centered horizontally and vertically in the space above the controls, TIME (mono label), the running time in `clock` (88px, `text-muted` until it runs) and TARGET 30:00 / TARGET 5 KM. No stopwatch row, rest, up-next card or set list, and no "Exercise 1 of 1".
- Pinned at the bottom: the distance (or reps) − value + control when the exercise tracks one, then BEGIN (primary); once begun, PAUSE / RESUME (secondary) beside FINISH (primary), stacked at large text sizes.
- FINISH keeps the time (and distance) as the session's result. Reviewed later it shows TIME, the time in `clock` and the distance, centered the same way (no date); tapping it opens "Result" to correct the time or distance. Adding a second exercise turns the session back into sets. Strength and mobility always have sets.

## 12c. Sets that differ, supersets and notes (03 Live session, 09 Build workout)

- An exercise's sets can differ: each set has a type (WARM-UP, WORKING, DROP, AMRAP), reps or a rep range ("8–12"), weight (or time / distance), its own rest and a short note ("RPE 9"). Coach writes these for drop sets, pyramids, top set + back-offs, AMRAP finishers, rest-pause and clusters.
- Build workout's Targets sheet: SETS, REPS, WEIGHT and REST change every set at once (a pyramid stepped up keeps its shape; a value that differs reads as a span, "125–135"). Below, an "EACH SET" group lists every set ("2 · 125 × 10 · DROP"); tapping one opens "Set N": type chips, Reps, Up to, Weight, Rest after, a note, and REMOVE SET. The first set can't be a drop. A NOTE field (tempo, effort, cues) sits above SAVE TARGETS.
- Workout rows show the span of sets ("3×12–6 · 60–75"). Long press and drag reorders the rows (no row menu). Each edge between two rows carries a link control on the row-number column (44pt target): a muted link when they aren't linked; tapping it links them. Two linked rows are a superset (tobacco link icon); three or more are a circuit (tobacco circuit icon, a ring with three stations, on every edge inside it). Linked rows lose the hairline between them. Tapping a tobacco icon unlinks there, splitting the group (a side left with one exercise stands alone). Linking a free row to a group adds it (a circuit). Linking two rows that are each already in a group asks "Link these exercises?" with CREATE SUPERSET (just those two pair up; their old partners are left) or LINK ALL INTO CIRCUIT. No "Superset A" text. Reordering keeps a group's exercises that stay side by side, in any order; a row dropped into a group splits it there.
- Live session: every set row shows its own planned numbers, with the type and note as a mono line under them (tobacco on the current set). A drop starts from its own lighter target and follows with no rest. Both exercises of a superset show at once as two columns, names a size down (`title`), with a tobacco link icon in the gutter beside the names. The one being logged scales up slightly (1.03) and the other scales down slightly (0.94), each from its outer edge; the waiting one has a muted name and no current set, and tapping its name makes it current. In a column, long set values shrink to fit and ADD SET / REMOVE SET stack. At accessibility text sizes the pair stacks vertically, joined by the link. The steppers and LOG SET act on the current one; logging a set moves to the other with no rest, and the rest starts once the round is done. The exercise note sits under the name. A circuit shows one exercise at a time, full size, under a round strip: the circuit icon with "CIRCUIT · ROUND 2 OF 3", then every exercise's name in order (current in tobacco, finished muted with a check), scrolling sideways to the screen edges and keeping the current one in view; tapping a name logs it next. Logging moves round the circuit with no rest; the rest comes after the round. Up next skips the whole group.
- "This session" sheet (opened from Up next): long press and drag reorders the exercises during a live session, the same system reorder as Build workout and with the same group rules. The new order is saved to the workout, like an exercise added mid-session, and the current exercise stays current wherever it lands. A finished session's list can't be reordered.
- Sets per exercise: 1 to 50 (a 30-minute EMOM fits), so a typed set count out of range reads "BETWEEN 1 AND 50".

## 13. Profile (14)
 
- Opened by tapping the avatar + name row at the top of 05 Settings. Hides the tab bar.
- Header: Cancel (muted) · "PROFILE" wordmark · Save (tobacco; muted and disabled while the name is empty or a body detail is implausible). Cancel and the back swipe ask before discarding changes. 128px avatar circle (`surface-deep` fill, 1px tobacco ring) showing the photo, or the name's first letter when there is no photo. A 36px tobacco camera badge sits on its lower right, with "CHANGE PHOTO" (tobacco mono) below; the avatar, badge and label are one button. No photo-source caption.
- Tapping the avatar, the badge or CHANGE PHOTO opens a bottom sheet "Profile photo": Take photo · Choose from Photos · Remove photo (only when a photo is set) · CANCEL.
- NAME input (56px) with helper "SHOWN ON TODAY AND IN COACH".
- BODY DETAILS section (mono label, then the helper "Optional. Coach uses these to pitch starting weights and recovery."), all optional, between NAME and GOALS, one row each with the name on the left and a 52px field on the right, values aligned in one column (name above value at accessibility text sizes): AGE ("yrs" suffix), GENDER (segmented Female · Male; tapping the selected one clears it), HEIGHT ("ft" + "in" fields with lb, one "cm" field with kg), WEIGHT (unit suffix, one decimal). Implausible values disable Save and a destructive-colour line under the details reads "CHECK YOUR AGE" / "CHECK YOUR HEIGHT" / "CHECK YOUR WEIGHT". An empty name shows "ADD A NAME TO SAVE" in the same colour under NAME. Coach reads them with the goals.
- GOALS: a 132px free-text box with a dictation button (30px circle in a 44px target) at its lower right. While dictating, the mic circle fills tobacco and a tobacco mono line reads "LISTENING · TAP THE MIC TO STOP". Below it, suggestion chips (Build strength · Run a 5K under 25 minutes · Train four days a week) that add a line to the box and disappear once used, then the Coach icon and a 14px muted line: "Coach uses your goals to suggest workouts, plans and weights." Sample goals: Squat 120 kg by spring · 5K under 25 minutes · four days a week, under an hour each.
- There is no Save button at the end of the form: Save lives in the header, so it is reachable without scrolling and never rides up over the fields with the keyboard.
- Settings' profile row shows what Coach has to work with under the name: "ADD GOALS AND BODY DETAILS" when empty, otherwise e.g. "GOALS SET · 3 OF 4 DETAILS" / "DETAILS COMPLETE".
