import SwiftUI

/// Living reference of every token and component. Built only from the design system itself.
struct DesignSystemGallery: View {
    @State private var tab: SBTab = .home
    @State private var filter = "All"
    @State private var option = "Any"
    @State private var segment = 0
    @State private var prompt = ""
    @State private var name = "Alex"
    @State private var goals = ""
    @State private var listening = false
    @State private var rest = true
    @State private var folderOpen = true
    @State private var sheetOpen = false
    @State private var folderChoice = "Gym days"

    var body: some View {
        VStack(spacing: 0) {
            SBScreen {
                SBHeader("Design system")
            } content: {
                VStack(alignment: .leading, spacing: SBLayout.sectionGapLarge) {
                    colors
                    typography
                    spacing
                    icons
                    marks
                    buttons
                    controls
                    rows
                    card
                }
                .padding(.top, SBLayout.headerGap)
            }
            SBTabBar(selection: $tab)
        }
        .ignoresSafeArea(edges: .bottom)
        .preferredColorScheme(.dark)
        .sbSheet(isPresented: $sheetOpen) {
            VStack(alignment: .leading, spacing: 0) {
                SBSheetHeader(title: "Upper Push", eyebrow: "Move to folder")
                VStack(spacing: 0) {
                    ForEach(["Gym days", "Running"], id: \.self) { folder in
                        SBRadioRow(folder, isSelected: folderChoice == folder, icon: .folder) { folderChoice = folder }
                    }
                    SBRadioRow("No folder", isSelected: folderChoice == "No folder", reservesIconSpace: true) {
                        folderChoice = "No folder"
                    }
                }
                .sbRuleAbove()
                .padding(.top, SBSpace.s18)
                Button("New folder") {}.buttonStyle(.sbDashed).padding(.top, SBSpace.s16)
            }
        }
    }

    // MARK: Sections

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: SBLayout.labelGapLarge) {
            SBEyebrow(title)
            content()
        }
    }

    private var colors: some View {
        section("Color") {
            let tokens: [(String, Color)] = [
                ("bg", SBColor.bg), ("surface", SBColor.surface), ("surfaceDeep", SBColor.surfaceDeep),
                ("line", SBColor.line), ("text", SBColor.text), ("textMuted", SBColor.textMuted),
                ("accent", SBColor.accent), ("onAccent", SBColor.onAccent), ("oud", SBColor.oud), ("smoke", SBColor.smoke),
            ]
            SBChipGroup(spacing: SBSpace.s8) {
                ForEach(tokens, id: \.0) { token in
                    VStack(alignment: .leading, spacing: SBSpace.s6) {
                        RoundedRectangle(cornerRadius: SBRadius.box)
                            .fill(token.1)
                            .overlay { RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline) }
                            .frame(width: SBSize.Control.rowItem, height: SBSize.Control.row)
                        Text(token.0).sbText(.meta)
                    }
                }
            }
        }
    }

    private var typography: some View {
        section("Type") {
            VStack(alignment: .leading, spacing: SBSpace.s12) {
                Text("Today").sbText(.display)
                Text("Lower body").sbText(.heading)
                Text("Fine-tune").sbText(.title)
                Text("Back Squat").sbText(.itemTitle)
                Text("Back Squat · today").sbText(.itemTitleStrong)
                Text("Say or type what you want…").sbText(.bodyLarge)
                Text("Optional. Coach decides anything you leave on Any.").sbText(.body)
                Text("Coach uses your goals to suggest workouts, plans and weights.").sbText(.bodySmall)
                Text("Sweatbook").sbText(.wordmark)
                Text("Saturday · 14 Nov").sbText(.eyebrow)
                Text("Gym days").sbText(.eyebrowStrong)
                Text("6 exercises · 52 min").sbText(.meta)
                Text("Start workout").sbText(.button)
                Text("New folder").sbText(.buttonSmall)
                Text("87.5 × 5").sbText(.value)
                Text("01:24").sbText(.number)
            }
        }
    }

    private var spacing: some View {
        section("Spacing") {
            let steps: [CGFloat] = [SBSpace.s4, SBSpace.s6, SBSpace.s8, SBSpace.s10, SBSpace.s12, SBSpace.s14,
                                    SBSpace.s16, SBSpace.s18, SBSpace.s20, SBSpace.s24, SBSpace.s28, SBSpace.s32]
            VStack(alignment: .leading, spacing: SBSpace.s6) {
                ForEach(steps, id: \.self) { step in
                    HStack(spacing: SBSpace.s12) {
                        Text("\(Int(step))").sbText(.value).frame(width: SBSize.Icon.xl * 2, alignment: .leading)
                        Rectangle().fill(SBColor.accent).frame(width: step, height: SBSize.Icon.xs)
                    }
                }
            }
        }
    }

    private var icons: some View {
        section("Icons") {
            SBChipGroup(spacing: SBSpace.s16) {
                ForEach(SBIcon.allCases, id: \.self) { icon in
                    SBIconView(icon, color: SBColor.text)
                        .frame(width: SBSize.touchTarget, height: SBSize.touchTarget)
                        .overlay { RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline) }
                }
                ForEach(SBTab.allCases, id: \.self) { tab in
                    SBIconView(tab.icon, variant: .filled, color: SBColor.accent)
                        .frame(width: SBSize.touchTarget, height: SBSize.touchTarget)
                        .overlay { RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline) }
                }
                SBThinkingMark()
                    .frame(width: SBSize.touchTarget, height: SBSize.touchTarget)
                    .overlay { RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline) }
            }
        }
    }

    private var marks: some View {
        section("Workout types") {
            VStack(alignment: .leading, spacing: SBSpace.s12) {
                ForEach(SBWorkoutKind.allCases, id: \.self) { kind in
                    HStack(spacing: SBSpace.s16) {
                        SBTypeMark(kind: kind, state: .done).inSlot()
                        SBTypeMark(kind: kind, state: .planned).inSlot()
                        SBTypeMark(kind: kind, state: .today).inSlot()
                        SBTypeMark(kind: kind, size: SBSize.Mark.l).inCell()
                        Text(kind.label).sbText(.meta)
                    }
                }
            }
        }
    }

    private var buttons: some View {
        section("Buttons") {
            VStack(spacing: SBSpace.s12) {
                Button {} label: {
                    HStack(spacing: SBSpace.s12) {
                        SBIconView(.play, size: SBSize.Icon.m, color: SBColor.onAccent)
                        Text("Start workout")
                    }
                }
                .buttonStyle(.sbPrimary)
                Button("Log set") {}.buttonStyle(.sbPrimary(.large))
                Button("Add a name to save") {}.buttonStyle(.sbPrimary).disabled(true)
                Button("Open draft") {}.buttonStyle(.sbSecondary)
                Button("New folder") {}.buttonStyle(.sbDashed)
                HStack(spacing: SBSpace.s12) {
                    SBIconButton(.back, label: "Back") {}
                    SBIconButton(.add, label: "New workout", style: .circle) {}
                    SBActionButton(label: "Build", style: .outline) {}
                    SBActionButton("Ask", label: "Ask") {}
                    SBIconButton(.more, label: "Row actions", color: SBColor.textMuted) {}
                    Spacer()
                    Button("Done") {}.buttonStyle(.sbText)
                }
            }
        }
    }

    private var controls: some View {
        section("Controls") {
            VStack(alignment: .leading, spacing: SBSpace.s16) {
                SBChipGroup(spacing: SBLayout.chipGapCompact) {
                    SBChip("All", isSelected: filter == "All", kind: .filter) { filter = "All" }
                    SBChip("Strength", isSelected: filter == "Strength", kind: .filter, mark: .strength) { filter = "Strength" }
                    SBChip("Cardio", isSelected: filter == "Cardio", kind: .filter, mark: .cardio) { filter = "Cardio" }
                    SBChip("Mobility", isSelected: filter == "Mobility", kind: .filter, mark: .mobility) { filter = "Mobility" }
                }
                SBChipGroup {
                    ForEach(["Any", "Upper body", "Lower body", "Full body"], id: \.self) { value in
                        SBChip(value, isSelected: option == value) { option = value }
                    }
                }
                SBChip("Is my bench improving?", isSelected: false, kind: .suggestion) {}
                SBSegmented(options: [(0, "Week"), (1, "Month")], selection: $segment)
                SBTextField(placeholder: "Say or type what you want…", text: $prompt) {
                    SBDictationButton(isListening: listening) { listening.toggle() }
                    SBSubmitButton(label: "Ask") {}
                        .disabled(prompt.isEmpty)
                }
                SBTextField("Name", text: $name, size: .compact, filled: true)
                SBTextArea(placeholder: "Squat 120 kg by spring…", text: $goals, isListening: listening) { listening.toggle() }
                Toggle(isOn: $rest) { Text("Rest timer").sbText(.bodyLarge) }.toggleStyle(.sb)
            }
        }
    }

    private var rows: some View {
        section("Rows") {
            VStack(spacing: 0) {
                SBFolderHeader(name: "Gym days", count: 2, isOpen: $folderOpen) {
                    Button("Rename", systemImage: "pencil") {}
                    Button("Delete folder", systemImage: "trash", role: .destructive) {}
                }
                SBValueRow(title: "Back Squat", value: "4 × 5", size: .compact)
                SBDisclosureRow("Exercises", icon: .exercises) {}
                SBDisclosureRow("Fine-tune", summary: "Optional", opensSheet: true, muted: true) { sheetOpen = true }
                SBRow(size: .large) {
                    Text("87.5 × 5").sbText(.itemTitleStrong)
                } trailing: {
                    Text("85 × 5").sbText(.value)
                    SBTrendIcon(trend: SBTrend(weight: 87.5, reps: 5, lastWeight: 85, lastReps: 5))
                }
            }
        }
    }

    private var card: some View {
        section("Card") {
            SBCard {
                VStack(alignment: .leading, spacing: 0) {
                    SBEyebrow("Planned · Strength", mark: .strength)
                    Text("Lower body").sbText(.heading).padding(.top, SBSpace.s10)
                    Text("6 exercises · 52 min").sbText(.meta).padding(.top, SBSpace.s8)
                    SBCoachLabel("Ask Coach", strong: true).padding(.top, SBSpace.s16)
                }
            }
        }
    }
}

#Preview {
    DesignSystemGallery()
}
