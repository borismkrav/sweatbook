import SwiftData
import SwiftUI

/// 08 Equipment — what the person's gym has, grouped by kind, each switchable on or off.
/// Starts empty; with nothing here, exercises aren't filtered by equipment.
struct EquipmentScreen: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Equipment.name) private var equipment: [Equipment]

    @State private var editing: EquipmentEdit?
    @State private var deleting: Equipment?
    @State private var browsingCatalog = false
    @State private var closed: Set<EquipmentCategory> = []

    private var groups: [(category: EquipmentCategory, items: [Equipment])] {
        EquipmentCategory.allCases.compactMap { category in
            let items = equipment.filter { $0.category == category }
            return items.isEmpty ? nil : (category, items)
        }
    }

    var body: some View {
        SBScreen {
            SBHeader(String(localized: "Equipment")) {
                SBBackButton()
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if equipment.isEmpty {
                    EmptyStateView(
                        label: String(localized: "No equipment yet"),
                        message: String(localized: "Add what your gym has. Coach and the exercise library use it to suggest exercises you can do."),
                        actionTitle: String(localized: "Add equipment")
                    ) { browsingCatalog = true }
                    .padding(.top, SBLayout.headerGap)
                    newEquipmentButton
                } else {
                    Text(summary).sbText(.meta)
                        .padding(.top, SBLayout.headerGap)
                    // Same rhythm as the folders on Workouts; each header carries its own slack above.
                    VStack(spacing: SBSpace.s12) {
                        ForEach(groups, id: \.category) { group in
                            section(group.category, items: group.items)
                        }
                    }
                    .padding(.top, SBSpace.s8)
                    Button(String(localized: "Add equipment")) { browsingCatalog = true }
                        .buttonStyle(.sbDashed)
                        .padding(.top, SBSpace.s16)
                    newEquipmentButton
                }
            }
        }
        .navigationDestination(isPresented: $browsingCatalog) {
            AddEquipmentScreen().sbPushTransition()
        }
        .sbSheet(item: $editing) { edit in
            EquipmentEditSheet(edit: edit) { editing = nil }
        }
        .confirmationDialog(
            String(localized: "Delete \(deleting?.name ?? "")?"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible
        ) {
            Button(String(localized: "Delete"), role: .destructive) {
                if let deleting { context.delete(deleting) }
                deleting = nil
            }
        } message: {
            Text("Exercises that use it keep their equipment type.")
        }
    }

    /// Something the catalog doesn't have, named by the person.
    private var newEquipmentButton: some View {
        Button(String(localized: "New equipment")) { editing = .new }
            .buttonStyle(.sbText)
            .frame(maxWidth: .infinity)
            .padding(.top, SBSpace.s8)
    }

    private var summary: String {
        let available = equipment.filter(\.isAvailable).count
        return String(localized: "\(available) of \(equipment.count) available · used to filter exercises")
    }

    /// A kind of equipment as a collapsible folder (DESIGN.md §11), so a long gym list stays scannable.
    private func section(_ category: EquipmentCategory, items: [Equipment]) -> some View {
        let isOpen = Binding(
            get: { !closed.contains(category) },
            set: { open in
                if open { closed.remove(category) } else { closed.insert(category) }
            }
        )
        return VStack(alignment: .leading, spacing: 0) {
            SBFolderHeader(name: category.label, count: items.count, isOpen: isOpen)
            if isOpen.wrappedValue {
                SBSection {
                    ForEach(items) { item in row(item) }
                }
            }
        }
    }

    private func row(_ item: Equipment) -> some View {
        EquipmentRow(item: item)
            // Not `role: .destructive`: that removes the row at once, before the confirmation is answered.
            .swipeActions(edge: .trailing) {
                Button(String(localized: "Delete"), systemImage: "trash") { deleting = item }
                    .tint(SBColor.destructive)
            }
            .contextMenu {
                Button(String(localized: "Rename"), systemImage: "pencil") { editing = .existing(item) }
                Button(String(localized: "Delete"), systemImage: "trash", role: .destructive) { deleting = item }
            }
            .accessibilityActions {
                Button(String(localized: "Rename")) { editing = .existing(item) }
                Button(String(localized: "Delete")) { deleting = item }
            }
    }
}

private struct EquipmentRow: View {
    @Bindable var item: Equipment

    var body: some View {
        Toggle(isOn: $item.isAvailable) {
            Text(item.name).sbText(.bodyLarge, color: item.isAvailable ? SBColor.text : SBColor.textMuted)
        }
        .toggleStyle(.sb)
        .frame(minHeight: SBSize.Control.row)
    }
}

// MARK: - Add / rename

/// Adding a new item, or renaming one.
enum EquipmentEdit: Identifiable {
    case new
    case existing(Equipment)

    var id: String {
        switch self {
        case .new: "new"
        case .existing(let item): "\(item.persistentModelID.hashValue)"
        }
    }
}

struct EquipmentEditSheet: View {
    let edit: EquipmentEdit
    /// Starting name for a new item, e.g. what the person searched for.
    var suggestedName = ""
    var onCreate: ((Equipment) -> Void)?
    let onDone: () -> Void

    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var category: EquipmentCategory = .freeWeights
    @FocusState private var focused: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: isNew ? String(localized: "New equipment") : String(localized: "Rename equipment"),
                          actionTitle: String(localized: "Cancel"), action: onDone)

            Text("Name").sbText(.eyebrow).padding(.top, SBSpace.s16)
            SBTextField(String(localized: "e.g. Adjustable bench"), text: $name, filled: true)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(save)
                .padding(.top, SBSpace.s10)
                .accessibilityLabel(String(localized: "Name"))

            Text("Kind").sbText(.eyebrow).padding(.top, SBSpace.s20)
            VStack(spacing: 0) {
                ForEach(EquipmentCategory.allCases, id: \.self) { option in
                    SBRadioRow(option.label, isSelected: option == category) { category = option }
                }
            }
            .sbRuleAbove()
            .padding(.top, SBSpace.s8)

            Button(trimmed.isEmpty ? String(localized: "Add a name to save") : String(localized: "Save"), action: save)
                .buttonStyle(.sbPrimary(.compact))
                .disabled(trimmed.isEmpty)
                .padding(.top, SBSpace.s24)
        }
        .onAppear {
            switch edit {
            case .new:
                name = suggestedName.trimmingCharacters(in: .whitespacesAndNewlines)
            case .existing(let item):
                name = item.name
                category = item.category
            }
            focused = true
        }
    }

    private var isNew: Bool {
        if case .new = edit { true } else { false }
    }

    private func save() {
        guard !trimmed.isEmpty else { return }
        switch edit {
        case .new:
            let item = Equipment(name: trimmed, category: category)
            context.insert(item)
            onCreate?(item)
        case .existing(let item):
            item.name = trimmed
            item.category = category
        }
        onDone()
    }
}

// MARK: - Picker

/// Picks one item from the person's gym for an exercise (07 New exercise › Equipment).
struct EquipmentPicker: View {
    let selection: Equipment?
    let onPick: (Equipment?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Equipment.name) private var equipment: [Equipment]
    @State private var adding = false
    /// Made in the New equipment sheet; picked once the sheet is gone, since picking leaves this screen.
    @State private var created: Equipment?

    var body: some View {
        SBScreen {
            SBHeader(title: String(localized: "From my gym")) {
                SBBackButton()
            } trailing: {
                SBIconButton(.add, label: String(localized: "New equipment"), style: .circle) { adding = true }
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if equipment.isEmpty {
                    EmptyStateView(
                        label: String(localized: "No equipment yet"),
                        message: String(localized: "Add the machine or item this exercise uses."),
                        actionTitle: String(localized: "New equipment")
                    ) { adding = true }
                } else {
                    SBSection {
                        SBRadioRow(String(localized: "None"), isSelected: selection == nil) { pick(nil) }
                        ForEach(equipment) { item in
                            SBRadioRow(item.name, isSelected: item.persistentModelID == selection?.persistentModelID,
                                       note: item.category.label) { pick(item) }
                        }
                    }
                }
            }
            .padding(.top, SBLayout.headerGap)
        }
        .sbSheet(isPresented: $adding, onDismiss: {
            if let created { pick(created) }
            created = nil
        }) {
            EquipmentEditSheet(edit: .new, onCreate: { created = $0 }, onDone: { adding = false })
        }
    }

    private func pick(_ item: Equipment?) {
        onPick(item)
        dismiss()
    }
}

#if DEBUG
#Preview("Equipment") {
    NavigationStack { EquipmentScreen() }
        .modelContainer(SampleData.previewContainer())
        .preferredColorScheme(.dark)
}

#Preview("Equipment · empty") {
    NavigationStack { EquipmentScreen() }
        .modelContainer((try? Persistence.makeInMemoryContainer()) ?? SampleData.previewContainer())
        .preferredColorScheme(.dark)
}
#endif
