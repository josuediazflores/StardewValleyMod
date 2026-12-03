import SwiftUI

struct SidebarView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                JunimoIcon(name: "Junimo_Green", size: 28)
                    .accessibilityHidden(true)
                Text(verbatim: "ModDew Valley")
                    .font(.stardew(size: 26))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(Color.sidebarText)
            .padding(.horizontal, 16)
            .padding(.top, 9)
            .padding(.bottom, 16)

            ForEach(SidebarItem.allCases) { item in
                let selected = appState.sidebarSelection == item
                Button {
                    appState.sidebarSelection = item
                } label: {
                    HStack(spacing: 10) {
                        stardewIcon(for: item)
                            .accessibilityHidden(true)
                        Text(item.displayName)
                            .font(.system(size: 14, weight: selected ? .semibold : .medium))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if item == .modpacks {
                            counter(appState.modpacks.count)
                        } else if item == .installedMods {
                            if appState.modUpdates.isEmpty {
                                counter(appState.mods.count)
                            } else {
                                Label(appState.modUpdates.count.formatted(), systemImage: "arrow.up.circle.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.sidebarText)
                                    .accessibilityLabel(L.s("installed_update_count", appState.modUpdates.count))
                            }
                        }
                    }
                    .foregroundStyle(Color.sidebarText)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 7).fill(Color.actionFill)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .padding(.horizontal, 8)
            }

            Spacer(minLength: 8)

            VStack(alignment: .leading, spacing: 4) {
                Divider().overlay(Color.sidebarSecondary.opacity(0.45))
                    .padding(.bottom, 6)

                if let update = appState.availableUpdate, let url = URL(string: update.htmlURL) {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label(L.s("settings_update_available", update.version), systemImage: "arrow.up.circle.fill")
                    }
                }

                Button {
                    appState.launchGame()
                } label: {
                    HStack(spacing: 9) {
                        JunimoIcon(name: appState.selectedJunimoName, size: 18)
                            .accessibilityHidden(true)
                        Text(L.s("modpack_list_play"))
                        Spacer()
                    }
                    .frame(minHeight: 26)
                    .contentShape(Rectangle())
                }
                .disabled(!appState.settings.isSMAPIInstalled)
                .help(L.s("modpack_list_play_help"))
                .accessibilityLabel(L.s("modpack_list_play_help"))

                Button {
                    openSettings()
                } label: {
                    Label(L.s("sidebar_settings"), systemImage: "gearshape")
                        .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
                        .contentShape(Rectangle())
                }

                if appState.settings.isGamePathValid {
                    let ready = appState.settings.isSMAPIInstalled
                    Label {
                        Text(ready ? L.s("sidebar_smapi_ready") : L.s("sidebar_smapi_not_found"))
                    } icon: {
                        Image(systemName: ready ? "checkmark.circle.fill" : "exclamationmark.circle")
                    }
                    .font(.caption)
                    .foregroundStyle(Color.sidebarSecondary)
                    .padding(.top, 2)
                } else {
                    Button {
                        appState.chooseGameFolder()
                    } label: {
                        Label(L.s("library_choose_game_folder"), systemImage: "folder")
                    }
                }
            }
            .buttonStyle(.plain)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Color.sidebarText)
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .frame(maxHeight: .infinity)
        .background(Color.sidebarWood.ignoresSafeArea())
        .navigationTitle("")
    }

    private func counter(_ count: Int) -> some View {
        Text(count, format: .number)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(Color.sidebarSecondary)
    }

    @ViewBuilder
    private func stardewIcon(for item: SidebarItem) -> some View {
        switch item {
        case .modpacks:
            if let nsImage = IconAssets.goldenScroll {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: 20, height: 20)
            } else {
                StardewIcon(type: .chest, size: 20)
            }
        case .browseNexus:
            if let nsImage = IconAssets.horseBook {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: 20, height: 20)
            } else {
                StardewIcon(type: .globe, size: 20)
            }
        case .installedMods:
            if let nsImage = IconAssets.robinsHammer {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: 20, height: 20)
            } else {
                StardewIcon(type: .chest, size: 20)
            }
        }
    }

    /// Sidebar PNGs loaded once and cached. The sidebar re-renders on nearly every state
    /// change, so loading these inline in `body` re-read them from disk each time.
    private enum IconAssets {
        static let goldenScroll = load("Golden_Scroll")
        static let horseBook = load("Horse_The_Book")
        static let robinsHammer = load("Robins_Hammer")

        private static func load(_ name: String) -> NSImage? {
            guard let url = Bundle.appBundle.url(forResource: name, withExtension: "png") else { return nil }
            return NSImage(contentsOf: url)
        }
    }
}
