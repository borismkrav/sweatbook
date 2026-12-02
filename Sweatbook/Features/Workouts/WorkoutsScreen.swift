import SwiftData
import SwiftUI

/// 11 Workouts — saved workouts in collapsible user folders (DESIGN.md §11), filterable by type.
struct WorkoutsScreen: View {
    @Environment(\.navigate) private var navigate
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Workout> { $0.isSaved && !$0.isArchived }, sort: WorkoutOrder.sort) private var workouts: [Workout]
    @Query(sort: \WorkoutFolder.createdAt) private var folders: [WorkoutFolder]

    @State private var filter: WorkoutType?
    @State private var closed: Set<PersistentIdentifier> = []
    @State private var noFolderClosed = false
    @State private var sheet: WorkoutsSheet?
    @State private var deletingFolder: WorkoutFolder?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The folder header a dragged workout is hovering over, outlined so the drop target is clear.
    @State private var dropTarget: WorkoutSection?
    /// While a row is lifted, No folder stays visible as a target even when it holds nothing.
    @State private var isDragging = false
    /// Bumped on each move into another folder; drives the confirmation haptic.
    @State private var refileCount = 0
    /// Bumped on each reorder within a folder; drives the lighter selection haptic.
    @State private var reorderCount = 0

    private func matches(_ workout: Workout) -> Bool { filter == nil || workout.type == filter }

    var body: some View {
        SBScreen {
            SBHeader(String(localized: "Workouts")) {
                SBBackButton()
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if workouts.isEmpty && folders.isEmpty {
                    EmptyStateView(
                        label: String(localized: "No workouts yet"),
                        message: String(localized: "Build one by hand, or let Coach draft it from a sentence."),
                        actionTitle: String(localized: "New workout")
                    ) { navigate(.workoutBuilder(WorkoutBuilderRoute())) }
                    .padding(.top, SBLayout.headerGap)
                } else {
                    Text(countLabel).sbText(.meta).padding(.top, SBLayout.headerGap)
                    filters.padding(.top, SBSpace.s20)
                    // Each folder header carries the slack of its 44pt target above its label, so a
                    // 12pt stack gap reads as the 32pt section gap of DESIGN.md §4.
                    VStack(spacing: SBSpace.s12) {
                        ForEach(folders) { folder in folderSection(folder) }
                        noFolderSection
                    }
                    .reorderContainer(for: Workout.self, itemID: \.persistentModelID, in: WorkoutSection.self) { difference in
                        let destination: PersistentIdentifier? = switch difference.destination.position {
                        case .before(let id): id
                        case .end: nil
                        }
                        move(difference.sources, to: difference.destination.collectionID, before: destination)
                    }
                    .dragContainer(for: WorkoutDragItem.self, itemID: \.workoutID) { workoutIDs in
                        workoutIDs.map { WorkoutDragItem(workoutID: $0) }
                    }
                    .padding(.top, SBSpace.s8)
                    VStack(spacing: SBSpace.s8) {
                        Button(String(localized: "New workout")) { navigate(.workoutBuilder(WorkoutBuilderRoute())) }
                        Button(String(localized: "New folder")) { sheet = .newFolder(moving: nil) }
                    }
                    .buttonStyle(.sbDashed)
                    .padding(.top, SBSpace.s16)
                }
            }
        }
        .sbSheet(item: $sheet) { sheet in
            switch sheet {
            case .move(let workout):
                MoveToFolderSheet(workout: workout, folders: folders) { self.sheet = nil } newFolder: {
                    self.sheet = .newFolder(moving: workout)
                }
            case .newFolder(let moving):
                FolderNameSheet(folder: nil, moving: moving) { self.sheet = nil }
            case .rename(let folder):
                FolderNameSheet(folder: folder, moving: nil) { self.sheet = nil }
            }
        }
        .confirmationDialog(
            String(localized: "Delete the folder \(deletingFolder?.name ?? "")?"),
            isPresented: Binding(get: { deletingFolder != nil }, set: { if !$0 { deletingFolder = nil } }),
            titleVisibility: .visible
        ) {
            Button(String(localized: "Delete folder"), role: .destructive) {
                if let deletingFolder { context.delete(deletingFolder) }
                deletingFolder = nil
            }
        } message: {
            Text("Its workouts move to No folder.")
        }
        .sensoryFeedback(.success, trigger: refileCount)
        .sensoryFeedback(.selection, trigger: reorderCount)
    }

    private var countLabel: String {
        let workoutsText = workouts.count == 1 ? String(localized: "1 workout") : String(localized: "\(workouts.count) workouts")
        let foldersText = folders.count == 1 ? String(localized: "1 folder") : String(localized: "\(folders.count) folders")
        return "\(workoutsText) · \(foldersText)"
    }

    // MARK: Filters

    private var filters: some View {
        SBChipGroup(spacing: SBLayout.chipGapCompact) {
            SBChip(String(localized: "All"), isSelected: filter == nil, kind: .filter) { filter = nil }
            ForEach(WorkoutType.allCases, id: \.self) { type in
                SBChip(type.label, isSelected: filter == type, kind: .filter, mark: type.mark) { filter = type }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Filter by type"))
    }

    // MARK: Sections

    @ViewBuilder private func folderSection(_ folder: WorkoutFolder) -> some View {
        let items = workouts.filter { $0.folder?.persistentModelID == folder.persistentModelID && matches($0) }
        // Folders with no match hide while a filter is on (DESIGN.md §11).
        if filter == nil || !items.isEmpty {
            let isOpen = Binding(
                get: { !closed.contains(folder.persistentModelID) },
                set: { open in
                    if open { closed.remove(folder.persistentModelID) } else { closed.insert(folder.persistentModelID) }
                }
            )
            VStack(alignment: .leading, spacing: 0) {
                SBFolderHeader(name: folder.name, count: items.count, isOpen: isOpen) {
                    folderActions(folder)
                }
                // Long press is a shortcut to the same actions as the visible Row actions button.
                .contextMenu { folderActions(folder) }
                .modifier(dropZone(.folder(folder.persistentModelID)))
                if isOpen.wrappedValue { group(items, in: .folder(folder.persistentModelID)) }
            }
        }
    }

    @ViewBuilder private func folderActions(_ folder: WorkoutFolder) -> some View {
        Button(String(localized: "Rename"), systemImage: "pencil") { sheet = .rename(folder) }
        Button(String(localized: "Delete folder"), systemImage: "trash", role: .destructive) { deletingFolder = folder }
    }

    @ViewBuilder private var noFolderSection: some View {
        let items = workouts.filter { $0.folder == nil && matches($0) }
        if !items.isEmpty || isDragging {
            VStack(alignment: .leading, spacing: 0) {
                SBFolderHeader(name: String(localized: "No folder"), count: items.count, isFolder: false,
                               isOpen: Binding(get: { !noFolderClosed }, set: { noFolderClosed = !$0 }))
                    .modifier(dropZone(.noFolder))
                if !noFolderClosed { group(items, in: .noFolder) }
            }
        }
    }

    /// An open section's rows on one `surface` group. An empty section still draws the group with
    /// one muted line, so it reads as a place to drop a workout rather than a stray header.
    private func group(_ items: [Workout], in section: WorkoutSection) -> some View {
        SBSection {
            if items.isEmpty {
                Text("Empty · move a workout here").sbText(.meta)
                    .frame(maxWidth: .infinity, minHeight: SBSize.Control.rowTall, alignment: .leading)
                    .modifier(dropZone(section))
            }
            ForEach(items) { workout in row(workout, in: items, section: section) }
                .reorderable(collectionID: section)
        }
    }

    // MARK: Moving

    private func folder(of section: WorkoutSection) -> WorkoutFolder? {
        guard case .folder(let id) = section else { return nil }
        return folders.first { $0.persistentModelID == id }
    }

    /// Moves workouts within a section, or into it at the top.
    private func move(_ ids: [PersistentIdentifier], to section: WorkoutSection, before destination: PersistentIdentifier?) {
        withAnimation(reduceMotion ? nil : SBMotion.standard) {
            switch WorkoutOrder.move(ids, to: folder(of: section), before: destination, in: context) {
            case .refiled: refileCount += 1
            case .reordered: reorderCount += 1
            case nil: break
            }
        }
    }

    /// A folder header (or an empty folder) takes a dropped workout at the top, so a collapsed
    /// folder is still a target.
    private func dropZone(_ section: WorkoutSection) -> FolderDropZone {
        FolderDropZone(isTargeted: dropTarget == section) { workoutIDs in
            dropTarget = nil
            let first = workouts.first { $0.folder?.persistentModelID == folder(of: section)?.persistentModelID }
            move(workoutIDs, to: section, before: first?.persistentModelID)
        } onHover: { hovering in
            if hovering {
                dropTarget = section
            } else if dropTarget == section {
                dropTarget = nil
            }
        }
    }

    // MARK: Rows

    private func row(_ workout: Workout, in items: [Workout], section: WorkoutSection) -> some View {
        HStack(spacing: 0) {
            Button {
                navigate(.workoutBuilder(WorkoutBuilderRoute(workoutID: workout.persistentModelID)))
            } label: {
                HStack(spacing: SBSpace.s16) {
                    SBTypeMark(kind: workout.type.mark, size: SBSize.Mark.m)
                        .frame(width: SBSize.Mark.slot)
                    VStack(alignment: .leading, spacing: SBSpace.s4) {
                        Text(workout.name).sbText(.itemTitle)
                        Text(workout.summary()).sbText(.meta)
                        if let repeats = workout.repeatLabel() {
                            Text(repeats).sbText(.meta, color: SBColor.accent)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: SBSize.Control.rowItem)
                .contentShape(Rectangle())
                // The lifted preview is the row itself, on its section's surface.
                .background(SBColor.surface)
                .contentShape(.dragPreview, RoundedRectangle(cornerRadius: SBRadius.box))
            }
            .buttonStyle(SBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint(String(localized: "Edits the workout"))
            .accessibilityActions { reorderActions(for: workout, in: items, section: section) }
            .draggable(containerItemID: workout.persistentModelID)
            .dragConfiguration(DragConfiguration(operationsWithinApp: .init(allowMove: true),
                                                 operationsOutsideApp: .init(allowCopy: false)))
            .onDragSessionUpdated { session in
                switch session.phase {
                case .initial, .active: isDragging = true
                default: isDragging = false
                }
            }

            SBIconButton(.more, label: String(localized: "Move \(workout.name) to a folder"), color: SBColor.textMuted,
                         alignment: .trailing) {
                sheet = .move(workout)
            }
        }
    }

    /// Move up / Move down for VoiceOver, which can't drag: past the neighbour shown on screen.
    @ViewBuilder private func reorderActions(for workout: Workout, in items: [Workout], section: WorkoutSection) -> some View {
        if let index = items.firstIndex(where: { $0.persistentModelID == workout.persistentModelID }) {
            if index > 0 {
                Button(String(localized: "Move up")) {
                    move([workout.persistentModelID], to: section, before: items[index - 1].persistentModelID)
                }
            }
            if index < items.count - 1 {
                Button(String(localized: "Move down")) {
                    move([workout.persistentModelID], to: section,
                         before: index + 2 < items.count ? items[index + 2].persistentModelID : nil)
                }
            }
        }
    }
}

/// A Workouts section: a folder, or No folder. Rows reorder within one and move between them.
private nonisolated enum WorkoutSection: Hashable, Sendable {
    case folder(PersistentIdentifier)
    case noFolder
}

/// Makes a folder header accept dropped workouts, outlined in accent while one hovers over it.
private struct FolderDropZone: ViewModifier {
    let isTargeted: Bool
    let onDrop: ([PersistentIdentifier]) -> Void
    let onHover: (Bool) -> Void

    func body(content: Content) -> some View {
        content
            .overlay {
                if isTargeted {
                    RoundedRectangle(cornerRadius: SBRadius.box)
                        .strokeBorder(SBColor.accent, lineWidth: SBStroke.hairline)
                }
            }
            .dropDestination(for: WorkoutDragItem.self) { _, session in
                onDrop(session.localSession?.draggedItemIDs(for: PersistentIdentifier.self) ?? [])
            }
            .dropConfiguration { _ in DropConfiguration(operation: .move) }
            .onDropSessionUpdated { session in
                switch session.phase {
                case .entering, .active: onHover(true)
                default: onHover(false)
                }
            }
    }
}

/// Which sheet Workouts is showing.
private enum WorkoutsSheet: Identifiable {
    case move(Workout)
    case newFolder(moving: Workout?)
    case rename(WorkoutFolder)

    var id: String {
        switch self {
        case .move(let workout): "move-\(workout.persistentModelID.hashValue)"
        case .newFolder: "new"
        case .rename(let folder): "rename-\(folder.persistentModelID.hashValue)"
        }
    }
}

// MARK: - Sheets

private struct MoveToFolderSheet: View {
    let workout: Workout
    let folders: [WorkoutFolder]
    let onDone: () -> Void
    let newFolder: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: workout.name, eyebrow: String(localized: "Move to folder"))
            VStack(spacing: 0) {
                ForEach(folders) { folder in
                    SBRadioRow(folder.name, isSelected: workout.folder?.persistentModelID == folder.persistentModelID,
                               icon: .folder) {
                        WorkoutOrder.file(workout, in: folder)
                        onDone()
                    }
                }
                SBRadioRow(String(localized: "No folder"), isSelected: workout.folder == nil, reservesIconSpace: true) {
                    WorkoutOrder.file(workout, in: nil)
                    onDone()
                }
            }
            .sbRuleAbove()
            .padding(.top, SBSpace.s18)
            Button(String(localized: "New folder"), action: newFolder)
                .buttonStyle(.sbDashed)
                .padding(.top, SBSpace.s16)
        }
    }
}

private struct FolderNameSheet: View {
    /// The folder being renamed; nil creates one.
    let folder: WorkoutFolder?
    /// A workout to move into the new folder.
    let moving: Workout?
    let onDone: () -> Void

    @Environment(\.modelContext) private var context
    @State private var name = ""
    @FocusState private var focused: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: folder == nil ? String(localized: "New folder") : String(localized: "Rename folder"),
                          actionTitle: String(localized: "Cancel"), action: onDone)
            Text("Name").sbText(.eyebrow).padding(.top, SBSpace.s16)
            SBTextField(String(localized: "e.g. Gym days"), text: $name, filled: true)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(save)
                .padding(.top, SBSpace.s10)
                .accessibilityLabel(String(localized: "Folder name"))
            Button(folder == nil ? String(localized: "Create folder") : String(localized: "Save"), action: save)
                .buttonStyle(.sbPrimary(.compact))
                .disabled(trimmed.isEmpty)
                .padding(.top, SBSpace.s24)
        }
        .onAppear {
            name = folder?.name ?? ""
            focused = true
        }
    }

    private func save() {
        guard !trimmed.isEmpty else { return }
        if let folder {
            folder.name = trimmed
        } else {
            let created = WorkoutFolder(name: trimmed)
            context.insert(created)
            if let moving { WorkoutOrder.file(moving, in: created) }
        }
        onDone()
    }
}

#if DEBUG
#Preview("Workouts") {
    NavigationStack { WorkoutsScreen() }
        .modelContainer(SampleData.previewContainer())
        .preferredColorScheme(.dark)
}

#Preview("Workouts · empty") {
    NavigationStack { WorkoutsScreen() }
        .modelContainer((try? Persistence.makeInMemoryContainer()) ?? SampleData.previewContainer())
        .preferredColorScheme(.dark)
}

#Preview("Workouts · largest text") {
    NavigationStack { WorkoutsScreen() }
        .modelContainer(SampleData.previewContainer())
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility5)
}
#endif
