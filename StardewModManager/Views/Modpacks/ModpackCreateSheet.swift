import SwiftUI

struct ModpackCreateSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var description = ""
    @State private var emblem = ModpackEmblem.strawberry

    private var enabledCount: Int {
        appState.mods.filter { $0.isEnabled }.count
    }

    private var disabledCount: Int {
        appState.mods.filter { !$0.isEnabled }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            Text(L.s("modpack_create_title"))
                .font(.stardew(size: 24))
                .foregroundStyle(Color.textDark)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Color.parchmentHeader)

            Divider()
                .overlay(Color.stardewDivider)

            // Form
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L.s("modpack_create_name"))
                        .font(.stardew(size: 16))
                        .foregroundStyle(Color.textDark)
                    TextField(L.s("modpack_create_name_placeholder"), text: $name)
                        .font(.system(size: 14))
                        .textFieldStyle(.roundedBorder)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(L.s("modpack_create_description"))
                        .font(.stardew(size: 16))
                        .foregroundStyle(Color.textDark)
                    TextField(L.s("modpack_create_desc_placeholder"), text: $description)
                        .font(.system(size: 14))
                        .textFieldStyle(.roundedBorder)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(L.s("modpack_emblem"))
                        .font(.stardew(size: 16))
                        .foregroundStyle(Color.textDark)
                    HStack(spacing: 8) {
                        ForEach(ModpackEmblem.allCases, id: \.self) { option in
                            Button {
                                emblem = option
                            } label: {
                                ModpackEmblemView(emblem: option)
                                    .padding(5)
                                    .background(Color.parchmentAlt, in: RoundedRectangle(cornerRadius: 5))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 5)
                                            .strokeBorder(emblem == option ? Color.actionInk : Color.cardBorder,
                                                          lineWidth: emblem == option ? 2 : 1)
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(option.displayName)
                            .accessibilityAddTraits(emblem == option ? .isSelected : [])
                            .help(option.displayName)
                        }
                        Text(emblem.displayName)
                            .font(.subheadline)
                            .foregroundStyle(Color.textMedium)
                    }
                }

                // Preview
                Text(L.s("modpack_create_preview", enabledCount, disabledCount))
                    .font(.stardew(size: 14))
                    .foregroundStyle(Color.textLight)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.parchmentAlt)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .padding(20)

            Spacer()

            // Buttons
            Divider()
                .overlay(Color.stardewDivider)

            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Text(L.s("common_cancel"))
                        .font(.stardew(size: 16))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.toggleOff.opacity(0.3))
                        .foregroundStyle(Color.textDark)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)

                Button {
                    appState.createModpackFromCurrentState(
                        name: name.trimmingCharacters(in: .whitespaces),
                        description: description.trimmingCharacters(in: .whitespaces),
                        emblem: emblem
                    )
                    dismiss()
                } label: {
                    Text(L.s("modpack_create_button"))
                        .font(.stardew(size: 16))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(name.trimmingCharacters(in: .whitespaces).isEmpty ? Color.stardewGreen.opacity(0.4) : Color.stardewGreen)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(16)
        }
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.parchment)
    }
}
