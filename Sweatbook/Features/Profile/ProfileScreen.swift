import PhotosUI
import SwiftData
import SwiftUI

/// 14 Profile — photo, name, body details and goals. Edits a draft and writes it on Save; leaving with
/// unsaved changes asks first.
struct ProfileScreen: View {
    @Query private var profiles: [UserProfile]

    var body: some View {
        if let profile = profiles.first {
            ProfileForm(profile: profile)
        }
    }
}

/// The form's text fields, in order, for keyboard focus.
private enum ProfileField {
    case name, age, height, heightInches, weight, goals

    /// The body details use number pads, which have no return key.
    var usesNumberPad: Bool { [.age, .height, .heightInches, .weight].contains(self) }

    /// The field Next moves to, in the order the form shows them.
    func next(usesFeetAndInches: Bool) -> ProfileField? {
        switch self {
        case .name: .age
        case .age: .height
        case .height: usesFeetAndInches ? .heightInches : .weight
        case .heightInches: .weight
        case .weight: .goals
        case .goals: nil
        }
    }
}

private struct ProfileForm: View {
    let profile: UserProfile

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var details: BodyDetailsDraft
    @State private var goals: String
    @State private var photoData: Data?
    @State private var photoSheet = false
    /// The picked photo option, run once the sheet is gone: the photo picker and camera can't
    /// present while it's still on screen.
    @State private var afterPhotoSheet: (() -> Void)?
    @State private var choosingPhoto = false
    @State private var takingPhoto = false
    @State private var pickedItem: PhotosPickerItem?
    @State private var confirmingDiscard = false
    @State private var dictation = Dictation()
    @FocusState private var focusedField: ProfileField?

    /// The body details as the form opened, so Save writes back only the fields that changed.
    private let initialDetails: BodyDetailsDraft

    init(profile: UserProfile) {
        self.profile = profile
        initialDetails = profile.bodyDetailsDraft
        _name = State(initialValue: profile.name)
        _details = State(initialValue: initialDetails)
        _goals = State(initialValue: profile.goals)
        _photoData = State(initialValue: profile.photoData)
    }

    /// Next and Done above the number pads, which have no key to leave the field with.
    @ToolbarContentBuilder private var numberPadToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            if let field = focusedField, field.usesNumberPad {
                Spacer()
                if let next = field.next(usesFeetAndInches: details.unit.usesFeetAndInches) {
                    Button(String(localized: "Next")) { focusedField = next }
                }
                Button(String(localized: "Done"), role: .confirm) { focusedField = nil }
            }
        }
    }

    private var canSave: Bool { !trimmedName.isEmpty && details.problem == nil }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasChanges: Bool {
        name != profile.name || details != initialDetails || goals != profile.goals || photoData != profile.photoData
    }

    var body: some View {
        SBScreen(scrolls: false) {
            SBHeader(title: String(localized: "Profile")) {
                Button(String(localized: "Cancel"), action: leave)
                    .buttonStyle(SBTextButtonStyle(color: SBColor.textMuted))
            } trailing: {
                Button(String(localized: "Save"), action: save)
                    .buttonStyle(SBTextButtonStyle(color: canSave ? SBColor.accent : SBColor.textMuted))
                    .disabled(!canSave)
                    .accessibilityIdentifier("profile-save")
            }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    photo.padding(.top, SBSpace.s28)
                    nameField.padding(.top, SBSpace.s20)
                    bodyDetails.padding(.top, SBLayout.sectionGap)
                    goalsField.padding(.top, SBLayout.sectionGap)
                }
                .padding(.bottom, SBLayout.bottomPin)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .toolbar { numberPadToolbar }
        }
        .swipeBackLocked(hasChanges)
        .sbSheet(isPresented: $photoSheet, onDismiss: {
            afterPhotoSheet?()
            afterPhotoSheet = nil
        }) { photoOptions }
        .photosPicker(isPresented: $choosingPhoto, selection: $pickedItem, matching: .images)
        .fullScreenCover(isPresented: $takingPhoto) {
            CameraPicker { image in photoData = ProfilePhoto.data(from: image) }
                .ignoresSafeArea()
        }
        .task(id: pickedItem) { await loadPickedPhoto() }
        .onChange(of: dictation.text) { _, text in
            if dictation.isListening { goals = text }
        }
        .confirmationDialog(String(localized: "Discard changes to your profile?"), isPresented: $confirmingDiscard,
                            titleVisibility: .visible) {
            Button(String(localized: "Discard changes"), role: .destructive) { dismiss() }
            Button(String(localized: "Keep editing"), role: .cancel) {}
        }
        .onDisappear { Task { await dictation.stop() } }
    }

    // MARK: Photo

    /// One control: the avatar, its camera badge and the label all open the same sheet.
    private var photo: some View {
        Button { photoSheet = true } label: {
            VStack(spacing: SBSpace.s16) {
                ProfileAvatar(name: trimmedName, photoData: photoData, size: SBSize.Circle.avatarLarge)
                    .overlay(alignment: .bottomTrailing) {
                        SBIconView(.takePhoto, size: SBSize.Icon.l, color: SBColor.onAccent)
                            .frame(width: SBSize.Circle.badge, height: SBSize.Circle.badge)
                            .background(SBColor.accent, in: Circle())
                            .overlay { Circle().strokeBorder(SBColor.bg, lineWidth: SBStroke.emphasis) }
                            .offset(x: SBSpace.s4, y: SBSpace.s4)
                    }
                Text("Change photo").sbText(.button, color: SBColor.accent)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityLabel(String(localized: "Change profile photo"))
    }

    private var photoOptions: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: String(localized: "Profile photo"))
                .padding(.bottom, SBSpace.s16)
            VStack(spacing: 0) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    photoOption(String(localized: "Take photo"), icon: .takePhoto) { takingPhoto = true }
                }
                photoOption(String(localized: "Choose from Photos"), icon: .photoLibrary) { choosingPhoto = true }
                if photoData != nil {
                    photoOption(String(localized: "Remove photo"), icon: .delete, isDestructive: true, showsChevron: false) {
                        photoData = nil
                    }
                }
            }
            .sbRuleAbove()
            Button(String(localized: "Cancel")) { photoSheet = false }
                .buttonStyle(.sbSecondary(.compact))
                .padding(.top, SBSpace.s24)
        }
    }

    private func photoOption(_ title: String, icon: SBIcon, isDestructive: Bool = false, showsChevron: Bool = true,
                             action: @escaping () -> Void) -> some View {
        Button {
            afterPhotoSheet = action
            photoSheet = false
        } label: {
            SBRow(size: .tall) {
                SBIconView(icon, color: isDestructive ? SBColor.destructive : SBColor.accent)
                Text(title).sbText(.bodyLarge, color: isDestructive ? SBColor.destructive : SBColor.text)
            } trailing: {
                if showsChevron { SBIconView(.chevronRight, color: SBColor.textMuted) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
    }

    private func loadPickedPhoto() async {
        guard let pickedItem, let data = try? await pickedItem.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return }
        photoData = ProfilePhoto.data(from: image)
        self.pickedItem = nil
    }

    // MARK: Fields

    private var nameField: some View {
        VStack(alignment: .leading, spacing: SBSpace.s10) {
            Text("Name").sbText(.eyebrow)
            SBTextField(String(localized: "Your name"), text: $name)
                .textContentType(.name)
                .submitLabel(.next)
                .focused($focusedField, equals: .name)
                .onSubmit { focusedField = .age }
                .accessibilityLabel(String(localized: "Name"))
            if trimmedName.isEmpty {
                Text("Add a name to save").sbText(.meta, color: SBColor.destructive)
            } else {
                Text("Shown on Home and in Coach").sbText(.meta)
            }
        }
    }

    private var bodyDetails: some View {
        VStack(alignment: .leading, spacing: SBSpace.s10) {
            Text("Body details").sbText(.eyebrow).accessibilityAddTraits(.isHeader)
            Text("Optional. Coach uses these to pitch starting weights and recovery.").sbText(.meta)
            BodyDetailsFields(details: $details, focusedField: $focusedField)
                .padding(.top, SBSpace.s6)
            if let problem = details.problem {
                Text(problem.message).sbText(.meta, color: SBColor.destructive)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
    }

    private var goalsField: some View {
        VStack(alignment: .leading, spacing: SBSpace.s10) {
            Text("Goals").sbText(.eyebrow)
            SBTextArea(
                placeholder: String(localized: "Type or dictate what you’re training for"),
                text: $goals,
                isListening: dictation.isListening
            ) {
                Task { await dictation.toggle(appendingTo: goals) }
            }
            .focused($focusedField, equals: .goals)
            .accessibilityLabel(String(localized: "Goals"))

            SBChipGroup {
                ForEach(GoalSuggestion.remaining(for: goals), id: \.self) { suggestion in
                    SBChip(suggestion, isSelected: false, kind: .suggestion) {
                        goals = GoalSuggestion.adding(suggestion, to: goals)
                    }
                }
            }

            switch dictation.state {
            case .listening, .preparing:
                Text("Listening · tap the mic to stop").sbText(.meta, color: SBColor.accent)
            case .unavailable, .microphoneDenied:
                DictationUnavailableNote(state: dictation.state)
            case .idle:
                EmptyView()
            }

            HStack(alignment: .top, spacing: SBSpace.s10) {
                SBIconView(.coach, variant: .mark, size: SBSize.Icon.m, color: SBColor.accent)
                Text("Coach uses your goals to suggest workouts, plans and weights.").sbText(.bodySmall)
            }
            .padding(.top, SBSpace.s4)
        }
        .sensoryFeedback(.start, trigger: dictation.state == .listening) { _, listening in listening }
    }

    // MARK: Save

    private func save() {
        profile.name = trimmedName
        profile.apply(details, openedWith: initialDetails)
        profile.goals = goals.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.photoData = photoData
        dismiss()
    }

    private func leave() {
        if hasChanges { confirmingDiscard = true } else { dismiss() }
    }
}

// MARK: - Body details

/// Age, gender, height and weight in a two-column grid, each with its label above, so four short
/// values take two rows. At accessibility text sizes the cells stack in one column so nothing is
/// squeezed. All optional; Coach reads them to pitch starting weights and recovery.
private struct BodyDetailsFields: View {
    @Binding var details: BodyDetailsDraft
    var focusedField: FocusState<ProfileField?>.Binding

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: SBSpace.s16) { cells }
            } else {
                Grid(alignment: .topLeading, horizontalSpacing: SBSpace.s16, verticalSpacing: SBSpace.s16) {
                    GridRow { age; gender }
                    GridRow { height; weight }
                }
            }
        }
        .onChange(of: details) { _, _ in details.sanitize() }
    }

    @ViewBuilder private var cells: some View {
        age
        gender
        height
        weight
    }

    private var age: some View {
        cell(String(localized: "Age")) {
            numberField(text: $details.age, unit: String(localized: "yrs"), field: .age,
                        label: String(localized: "Age in years"), identifier: "profile-age")
        }
    }

    private var gender: some View { cell(String(localized: "Gender")) { genderPicker } }

    private var height: some View { cell(String(localized: "Height")) { heightFields } }

    private var weight: some View {
        cell(String(localized: "Weight")) {
            numberField(text: $details.weight, unit: details.unit.symbol, field: .weight,
                        keyboard: .decimalPad, label: String(localized: "Weight in \(details.unit.symbol)"),
                        identifier: "profile-weight")
        }
    }

    private func cell(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: SBLayout.labelGap) {
            Text(title).sbText(.eyebrow).accessibilityHidden(true)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Picking the selected option again clears it, since not saying is a valid answer.
    private var genderPicker: some View {
        SBSegmented(
            options: Gender.allCases.map { (value: Optional($0), title: $0.label) },
            selection: Binding(
                get: { details.gender },
                set: { details.gender = $0 == details.gender ? nil : $0 }
            )
        )
        .frame(minHeight: SBSize.Control.fieldCompact)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Gender"))
    }

    @ViewBuilder private var heightFields: some View {
        if details.unit.usesFeetAndInches {
            HStack(spacing: SBSpace.s8) {
                numberField(text: $details.height, unit: String(localized: "ft"), field: .height,
                            label: String(localized: "Height, feet"), identifier: "profile-height-feet")
                numberField(text: $details.heightInches, unit: String(localized: "in"), field: .heightInches,
                            label: String(localized: "Height, inches"), identifier: "profile-height-inches")
            }
        } else {
            numberField(text: $details.height, unit: String(localized: "cm"), field: .height,
                        label: String(localized: "Height in centimeters"), identifier: "profile-height")
        }
    }

    private func numberField(text: Binding<String>, unit: String, field: ProfileField, keyboard: UIKeyboardType = .numberPad,
                             label: String, identifier: String) -> some View {
        SBTextField(placeholder: "", text: text, size: .compact) {
            Text(unit).sbText(.body, color: SBColor.textMuted)
                .padding(.trailing, SBSpace.s10)
                .accessibilityHidden(true)
        }
        .keyboardType(keyboard)
        .monospacedDigit()
        .focused(focusedField, equals: field)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - Photo helpers

enum ProfilePhoto {
    /// Long edge of the stored photo; the largest it is ever drawn is 128pt at 3×.
    private static let maxPixels: CGFloat = 512

    /// A small JPEG of `image`, so the store stays light.
    static func data(from image: UIImage) -> Data? {
        let scale = min(1, maxPixels / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.85)
    }
}

/// The system camera. SwiftUI has no camera picker, so this wraps UIKit's.
struct CameraPicker: UIViewControllerRepresentable {
    let onPick: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraDevice = .front
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker

        init(_ parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onPick(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

#if DEBUG
/// Sample data with body details filled in, in kilograms and centimeters.
@MainActor private func filledMetricContainer() -> ModelContainer {
    let container = SampleData.previewContainer()
    if let profile = try? container.mainContext.fetch(FetchDescriptor<UserProfile>()).first {
        profile.unit = .kilograms
        profile.ageYears = 34
        profile.gender = .female
        profile.heightCentimeters = 168
        profile.bodyWeightKilograms = 63.5
    }
    return container
}

#Preview("Profile, no body details") {
    NavigationStack { ProfileScreen() }
        .modelContainer(SampleData.previewContainer())
        .preferredColorScheme(.dark)
}

#Preview("Filled, metric") {
    NavigationStack { ProfileScreen() }
        .modelContainer(filledMetricContainer())
        .preferredColorScheme(.dark)
}

#Preview("Largest text") {
    NavigationStack { ProfileScreen() }
        .modelContainer(filledMetricContainer())
        .dynamicTypeSize(.accessibility5)
        .preferredColorScheme(.dark)
}
#endif
