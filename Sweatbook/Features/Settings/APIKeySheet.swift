import SwiftUI

/// Bottom sheet for entering, replacing or removing the API key of one provider.
/// The key goes straight to the Keychain; the field never shows a saved key.
/// The field deliberately has no `.password` content type: an API key isn't a login, and tagging it
/// as one limits password-manager AutoFill to login items instead of any field of any item.
struct APIKeySheet: View {
    let provider: CoachProvider
    let onDone: () -> Void

    @Environment(CoachService.self) private var coach
    @State private var draft = ""
    @State private var showsKey = false
    @State private var error: String?
    @FocusState private var focus: KeyField?

    /// Show/Hide swaps between two fields; giving each its own focus value lets focus follow the swap.
    private enum KeyField { case secure, plain }

    private var visibleField: KeyField { showsKey ? .plain : .secure }

    private var canSave: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var hasKey: Bool {
        if case .saved = coach.keyState(for: provider) { true } else { false }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("API key").sbText(.title).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(String(localized: "Cancel"), action: onDone).buttonStyle(SBTextButtonStyle(color: SBColor.textMuted))
            }

            Text(provider.keyLabel).sbText(.eyebrow)
                .padding(.top, SBSpace.s16)

            HStack(spacing: 0) {
                Group {
                    if showsKey {
                        TextField("", text: $draft, prompt: Text(placeholder).foregroundStyle(SBColor.textMuted))
                            .focused($focus, equals: .plain)
                    } else {
                        SecureField("", text: $draft, prompt: Text(placeholder).foregroundStyle(SBColor.textMuted))
                            .focused($focus, equals: .secure)
                    }
                }
                .sbText(.bodyLarge)
                .tint(SBColor.accent)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel(provider.keyLabel)

                Button(showsKey ? String(localized: "Hide") : String(localized: "Show")) {
                    showsKey.toggle()
                    focus = visibleField
                }
                .buttonStyle(.sbText)
                .padding(.horizontal, SBLayout.chipPadding)
                .accessibilityLabel(showsKey ? String(localized: "Hide key") : String(localized: "Show key"))
            }
            .padding(.leading, SBLayout.fieldPadding)
            .frame(minHeight: SBSize.Control.field)
            .background(SBColor.bg, in: RoundedRectangle(cornerRadius: SBRadius.box))
            .overlay {
                RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline)
            }
            .padding(.top, SBSpace.s10)

            Text(helper).sbText(.bodySmall)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, SBSpace.s12)

            if let error {
                Text(error).sbText(.bodySmall, color: SBColor.text)
                    .padding(.top, SBSpace.s8)
            }

            Button(canSave ? String(localized: "Save key") : String(localized: "Paste a key to save")) {
                Task { await save() }
            }
            .buttonStyle(.sbPrimary)
            .disabled(!canSave)
            .padding(.top, SBSpace.s24)

            if hasKey {
                Button(String(localized: "Remove key")) { Task { await remove() } }
                    .buttonStyle(SBTextButtonStyle(color: SBColor.destructive))
                    .frame(maxWidth: .infinity)
                    .padding(.top, SBSpace.s8)
            }
        }
        .onAppear { focus = visibleField }
    }

    private var placeholder: String { provider == .anthropic ? "sk-ant-…" : String(localized: "Bedrock API key") }

    private var helper: String {
        switch provider {
        case .anthropic:
            String(localized: "Stored in your iPhone’s Keychain and sent only to Anthropic when Coach answers. Create a key at console.anthropic.com.")
        case .bedrock:
            String(localized: "Stored in your iPhone’s Keychain and sent only to Amazon Bedrock when Coach answers. Create a key in the Amazon Bedrock console.")
        }
    }

    private func save() async {
        do {
            try await coach.saveKey(draft, for: provider)
            onDone()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func remove() async {
        do {
            try await coach.removeKey(for: provider)
            onDone()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
