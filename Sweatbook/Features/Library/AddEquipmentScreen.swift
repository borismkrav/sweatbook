import SwiftData
import SwiftUI

/// 08 Equipment › Add equipment — search the common-equipment catalog and add several items at
/// once. Anything not in the catalog goes through New equipment (+).
struct AddEquipmentScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var equipment: [Equipment]

    @State private var search = ""
    @State private var picked: Set<String> = []
    @State private var creating = false
    /// Set when New equipment saves; once its sheet has closed, the picks are added and the screen pops.
    @State private var createdCustom = false

    private var sections: [EquipmentCatalog.Section] { EquipmentCatalog.sections(matching: search) }
    private var owned: EquipmentNames { EquipmentNames(equipment.map(\.name)) }

    var body: some View {
        SBScreen(scrolls: false) {
            SBHeader(title: String(localized: "Add equipment")) {
                SBBackButton()
            } trailing: {
                SBIconButton(.add, label: String(localized: "New equipment"), style: .circle) { creating = true }
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                SearchField(String(localized: "Search equipment"), text: $search)
                    .padding(.top, SBLayout.headerGap)
                list
            }
        }
        .safeAreaInset(edge: .bottom) { addBar }
        .sbSheet(isPresented: $creating, onDismiss: {
            if createdCustom { finish() }
        }) {
            EquipmentEditSheet(edit: .new, suggestedName: search, onCreate: { _ in createdCustom = true }) {
                creating = false
            }
        }
    }

    // MARK: List

    @ViewBuilder private var list: some View {
        let sections = sections
        if sections.isEmpty {
            EmptyStateView(
                label: String(localized: "No matches"),
                message: String(localized: "It isn't in the list. Add it as new equipment."),
                actionTitle: String(localized: "New equipment")
            ) { creating = true }
            .padding(.top, SBSpace.s16)
            Spacer()
        } else {
            let owned = owned
            ScrollView {
                LazyVStack(alignment: .leading, spacing: SBLayout.sectionGap) {
                    ForEach(sections) { section in
                        SBSection(title: section.category.label) {
                            ForEach(section.items) { item in
                                CatalogRow(item: item, isOwned: owned.contains(item.name),
                                           isPicked: picked.contains(item.key)) { toggle(item) }
                            }
                        }
                    }
                }
                .padding(.top, SBLayout.sectionGap)
                .padding(.bottom, SBLayout.sectionGap)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
    }

    // MARK: Adding

    @ViewBuilder private var addBar: some View {
        if !picked.isEmpty {
            Button(picked.count == 1 ? String(localized: "Add 1 item") : String(localized: "Add \(picked.count) items"),
                   action: finish)
                .buttonStyle(.sbPrimary(.large))
                .padding(.horizontal, SBLayout.sideMargin)
                .padding(.top, SBSpace.s12)
                .padding(.bottom, SBLayout.bottomPin)
                .background(SBColor.bg)
        }
    }

    private func toggle(_ item: EquipmentCatalog.Item) {
        if picked.contains(item.key) { picked.remove(item.key) } else { picked.insert(item.key) }
    }

    private func finish() {
        EquipmentCatalog.add(picked, to: context, existing: equipment)
        dismiss()
    }
}

/// Catalog row: the name, and a plus that turns into a tobacco check when picked. Items already
/// in the gym say so and can't be picked again.
private struct CatalogRow: View {
    let item: EquipmentCatalog.Item
    let isOwned: Bool
    let isPicked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SBRow(size: .regular) {
                Text(item.name).sbText(.bodyLarge, color: isOwned ? SBColor.textMuted : SBColor.text)
            } trailing: {
                if isOwned {
                    Text("In my gym").sbText(.meta)
                } else {
                    SBIconView(isPicked ? .done : .add, color: isPicked ? SBColor.accent : SBColor.textMuted)
                        .frame(width: SBSize.Icon.xl)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .disabled(isOwned)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isPicked)
        .accessibilityHint(isOwned ? "" : String(localized: "Adds or removes it"))
    }
}

#if DEBUG
#Preview("Add equipment") {
    NavigationStack { AddEquipmentScreen() }
        .modelContainer(SampleData.previewContainer())
        .preferredColorScheme(.dark)
}

#Preview("Add equipment · empty gym") {
    NavigationStack { AddEquipmentScreen() }
        .modelContainer((try? Persistence.makeInMemoryContainer()) ?? SampleData.previewContainer())
        .preferredColorScheme(.dark)
}

#Preview("Add equipment · largest type") {
    NavigationStack { AddEquipmentScreen() }
        .modelContainer(SampleData.previewContainer())
        .dynamicTypeSize(.accessibility5)
        .preferredColorScheme(.dark)
}
#endif
