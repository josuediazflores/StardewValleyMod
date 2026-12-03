import SwiftUI

enum NexusBrowseTab: String, CaseIterable, Identifiable {
    case essentials = "Essentials"
    case trending = "Trending"
    case latest = "Latest"
    case search = "Search"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .essentials: L.s("nexus_essentials")
        case .trending: L.s("nexus_trending")
        case .latest: L.s("nexus_latest")
        case .search: L.s("nexus_search")
        }
    }
}

struct NexusBrowseView: View {
    @Environment(AppState.self) private var appState
    @State private var selectedTab: NexusBrowseTab = .essentials
    @FocusState private var focusedCardID: Int?
    @State private var selectedModForDetail: NexusModInfo?

    var body: some View {
        @Bindable var state = appState

        if !appState.settings.isAPIKeyValidated {
            NexusAPIKeySetupView()
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    ViewThatFits(in: .horizontal) {
                        StardewSegmentedPicker(selection: $selectedTab, label: { $0.displayName })
                            .fixedSize()
                        Picker(L.s("common_browse"), selection: $selectedTab) {
                            ForEach(NexusBrowseTab.allCases) { tab in
                                Text(tab.displayName).tag(tab)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                    Spacer(minLength: 4)
                    if let name = appState.settings.nexusUserName {
                        Label(name, systemImage: "person.circle")
                            .font(.system(size: 12))
                            .lineLimit(1)
                            .foregroundStyle(Color.textMedium)
                    }
                    Button(action: refreshCurrentTab) {
                        Label(L.s("nexus_refresh"), systemImage: "arrow.clockwise")
                            .labelStyle(.iconOnly)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.borderless)
                    .help(L.s("nexus_refresh"))
                }
                .foregroundStyle(Color.textDark)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)

                if selectedTab == .search {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(Color.textMedium)
                                .accessibilityHidden(true)
                            TextField(L.s("nexus_search_placeholder"), text: $state.nexusSearchText)
                                .textFieldStyle(.plain)
                                .onSubmit(search)
                        }
                        .font(.system(size: 13))
                        .foregroundStyle(Color.textDark)
                        .padding(.horizontal, 9)
                        .frame(height: 29)
                        .background(Color.parchmentAlt, in: RoundedRectangle(cornerRadius: 6))
                        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.cardBorder, lineWidth: 1) }

                        Button(L.s("nexus_search_button"), action: search)
                            .buttonStyle(.borderedProminent)
                            .foregroundStyle(.white)
                            .tint(Color.actionFill)
                            .disabled(appState.trimmedNexusSearchText.isEmpty)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                }
                Divider().overlay(Color.stardewDivider)
                // Content
                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text(L.s("nexus_loading"))
                            .font(.stardew(size: 16))
                            .foregroundStyle(Color.textMuted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = browseError {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 28))
                            .foregroundStyle(Color.stardewOrange)
                        Text(error)
                            .font(.system(size: 13))
                            .foregroundStyle(Color.textLight)
                            .multilineTextAlignment(.center)

                        Button(L.s("common_retry")) {
                            refreshCurrentTab()
                        }
                        .buttonStyle(.bordered)
                        .foregroundStyle(Color.actionInk)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: [
                            GridItem(.adaptive(minimum: 280, maximum: 520), spacing: 16, alignment: .top)
                        ], spacing: 18) {
                            ForEach(currentMods) { mod in
                                let isInstalled = installedNexusIDs.contains(mod.modId)
                                Button {
                                    selectedModForDetail = mod
                                } label: {
                                    NexusModCardView(mod: mod, isInstalled: isInstalled, isLikelyModpack: mod.isLikelyModpack)
                                        .contentShape(RoundedRectangle(cornerRadius: 8))
                                }
                                .buttonStyle(.plain)
                                .focusable()
                                .focused($focusedCardID, equals: mod.id)
                                .onKeyPress(keys: [.return, .space]) { _ in
                                    selectedModForDetail = mod
                                    return .handled
                                }
                                .overlay {
                                    if focusedCardID == mod.id {
                                        RoundedRectangle(cornerRadius: 8)
                                            .strokeBorder(Color.actionInk, lineWidth: 3)
                                            .allowsHitTesting(false)
                                    }
                                }
                                .accessibilityLabel(mod.displayName)
                                .accessibilityValue([isInstalled ? L.s("nexus_installed") : nil, mod.author, mod.summary]
                                    .compactMap { $0 }.joined(separator: ", "))
                                .onAppear {
                                    if mod.id == currentMods.last?.id { loadMore() }
                                }
                            }

                            if isLoadingMore {
                                ProgressView()
                                    .frame(maxWidth: .infinity)
                                    .padding()
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .background(Color.parchment)
            .sheet(item: $selectedModForDetail) { mod in
                let installedVersion = appState.mods.first { $0.nexusModID == mod.modId }?.manifest.version
                NexusModDetailView(mod: mod, installedVersion: installedVersion)
                    .environment(appState)
            }
            .task(id: selectedTab) {
                appState.nexusHasMore = true
                switch selectedTab {
                case .essentials:
                    if appState.nexusEssentialMods.isEmpty {
                        await appState.loadEssentialMods()
                    }
                case .trending:
                    if appState.nexusTrendingMods.isEmpty {
                        await appState.loadTrendingMods()
                    }
                case .latest:
                    if appState.nexusLatestMods.isEmpty {
                        await appState.loadLatestMods()
                    }
                case .search:
                    break
                }
            }
        }
    }

    private var installedNexusIDs: Set<Int> {
        Set(appState.mods.compactMap { $0.nexusModID })
    }

    private var currentMods: [NexusModInfo] {
        switch selectedTab {
        case .essentials: return appState.nexusEssentialMods
        case .trending: return appState.nexusTrendingMods
        case .latest: return appState.nexusLatestMods
        case .search: return appState.nexusSearch.results
        }
    }

    private var isLoading: Bool {
        selectedTab == .search ? appState.nexusSearch.isLoading && appState.nexusSearch.results.isEmpty : appState.isNexusLoading
    }

    private var isLoadingMore: Bool {
        selectedTab == .search ? appState.nexusSearch.isLoading && !appState.nexusSearch.results.isEmpty : appState.isNexusLoadingMore
    }

    private var browseError: String? {
        selectedTab == .search ? appState.nexusSearch.error : appState.nexusError
    }

    private func loadMore() {
        switch selectedTab {
        case .essentials: break
        case .trending: Task { await appState.loadMoreMods(tab: .trending) }
        case .latest: Task { await appState.loadMoreMods(tab: .latest) }
        case .search: appState.searchNexusMods(nextPage: true)
        }
    }

    private func search() {
        appState.searchNexusMods()
    }

    private func refreshCurrentTab() {
        switch selectedTab {
        case .essentials:
            appState.nexusEssentialMods = []
            Task { await appState.loadEssentialMods() }
        case .trending:
            appState.nexusTrendingMods = []
            Task { await appState.loadTrendingMods() }
        case .latest:
            appState.nexusLatestMods = []
            Task { await appState.loadLatestMods() }
        case .search:
            search()
        }
    }
}
