import SwiftUI

struct NearbyCompareSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var peerService = PeerSyncService()
    @State private var selectedModpack: Modpack?
    @State private var hasSent = false

    // Consent flow for peer-pushed mods: nothing is imported until the user
    // explicitly taps Install in the confirmation sheet.
    @State private var receivedZipURL: URL?
    @State private var receivedModNames: [String] = []
    @State private var receivedInstalledNames: Set<String> = []
    @State private var showReceivedConfirmation = false

    var body: some View {
        VStack(spacing: 16) {
            Text(L.s("nearby_title"))
                .font(.stardew(size: 22))
                .foregroundStyle(Color.textDark)

            if peerService.transferState != .idle {
                transferView
            } else {
                switch peerService.connectionState {
                case .idle, .searching:
                    searchingView
                case .connected(let peerName):
                    connectedView(peerName: peerName)
                case .received:
                    resultsView
                case .error(let message):
                    Text(message)
                        .font(.stardew(size: 14))
                        .foregroundStyle(Color.stardewRed)
                }
            }

            Spacer()

            Button(L.s("nearby_close")) {
                peerService.stopSearching()
                dismiss()
            }
            .font(.stardew(size: 16))
            .buttonStyle(.plain)
            .foregroundStyle(Color.textMuted)
        }
        .padding(24)
        .frame(width: 520, height: 560)
        .background(Color.parchment)
        .alert(
            L.s("nearby_invite_title", peerService.pendingInvitation?.peerName ?? ""),
            isPresented: Binding(
                get: { peerService.pendingInvitation != nil },
                set: { if !$0 { peerService.pendingInvitation?.respond(false) } }
            )
        ) {
            Button(L.s("nearby_invite_accept")) {
                peerService.pendingInvitation?.respond(true)
            }
            Button(L.s("nearby_invite_decline"), role: .cancel) {
                peerService.pendingInvitation?.respond(false)
            }
        } message: {
            Text(L.s("nearby_invite_message"))
        }
        .sheet(isPresented: $showReceivedConfirmation, onDismiss: {
            if receivedZipURL != nil { cancelReceivedMods() }
        }) {
            ReceivedModsConfirmationSheet(
                modNames: receivedModNames,
                installedNames: receivedInstalledNames,
                onInstall: confirmInstallReceivedMods,
                onCancel: cancelReceivedMods
            )
        }
        .onChange(of: peerService.connectedPeer) { _, peer in
            if peer == nil { hasSent = false }
        }
        .onDisappear {
            cancelReceivedMods()
            peerService.stopSearching()
        }
        .onAppear {
            // Capture the @State wrappers (not self) so this closure, which
            // peerService stores strongly, does not re-form a retain cycle back
            // to peerService via the enclosing view.
            peerService.onModsReceived = { [weak appState, weak peerService,
                                            receivedZipURL = _receivedZipURL,
                                            receivedModNames = _receivedModNames,
                                            receivedInstalledNames = _receivedInstalledNames,
                                            showReceivedConfirmation = _showReceivedConfirmation] zipURL in
                guard let appState, let peerService, receivedZipURL.wrappedValue == nil else {
                    try? FileManager.default.removeItem(at: zipURL)
                    return
                }
                receivedZipURL.wrappedValue = zipURL
                Task { @MainActor in
                    let names = await Task.detached(priority: .userInitiated) {
                        ModManagementService.peekModNames(from: zipURL)
                    }.value
                    guard receivedZipURL.wrappedValue == zipURL else { return }
                    receivedModNames.wrappedValue = names.isEmpty ? ["Received mods"] : names
                    receivedInstalledNames.wrappedValue = Set(appState.mods.map { $0.manifest.name })
                    peerService.transferState = .idle
                    showReceivedConfirmation.wrappedValue = true
                }
            }
        }
    }

    // MARK: - Searching State

    private var searchingView: some View {
        VStack(spacing: 16) {
            // Modpack picker
            VStack(alignment: .leading, spacing: 4) {
                Text(L.s("nearby_select_modpack"))
                    .font(.stardew(size: 14))
                    .foregroundStyle(Color.textMuted)
                Picker("", selection: $selectedModpack) {
                    Text(L.s("compare_select")).tag(nil as Modpack?)
                    ForEach(appState.modpacks) { mp in
                        Text(mp.name).tag(mp as Modpack?)
                    }
                }
                .labelsHidden()
            }

            if selectedModpack != nil {
                if !peerService.isSearching {
                    Button {
                        peerService.startSearching()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                                .font(.system(size: 12))
                            Text(L.s("nearby_start"))
                                .font(.stardew(size: 16))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.stardewBlue)
                        )
                    }
                    .buttonStyle(.plain)
                } else {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text(L.s("nearby_searching"))
                            .font(.stardew(size: 14))
                            .foregroundStyle(Color.textMuted)

                        if peerService.foundPeers.isEmpty {
                            Text(L.s("nearby_ensure"))
                                .font(.system(size: 11))
                                .foregroundStyle(Color.textMuted.opacity(0.7))
                                .multilineTextAlignment(.center)
                        } else {
                            VStack(spacing: 6) {
                                Text(L.s("nearby_found"))
                                    .font(.stardew(size: 13))
                                    .foregroundStyle(Color.textMuted)
                                ForEach(peerService.foundPeers, id: \.self) { peer in
                                    Button {
                                        peerService.connectToPeer(peer)
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: "laptopcomputer")
                                                .font(.system(size: 12))
                                            Text(peer.displayName)
                                                .font(.stardew(size: 15))
                                        }
                                        .foregroundStyle(Color.textDark)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .frame(maxWidth: .infinity)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6)
                                                .fill(Color.parchmentAlt)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 6)
                                                        .stroke(Color.frameBorder, lineWidth: 1)
                                                )
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            } else {
                Text(L.s("nearby_pick_first"))
                    .font(.stardew(size: 14))
                    .foregroundStyle(Color.textMuted)
            }
        }
    }

    // MARK: - Connected State

    private func connectedView(peerName: String) -> some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.stardewGreen)
                Text(L.s("nearby_connected", peerName))
                    .font(.stardew(size: 16))
                    .foregroundStyle(Color.stardewGreen)
            }

            if !hasSent {
                VStack(spacing: 12) {
                    sendProfileButton

                    // Send full modpack with files
                    Button {
                        sendFullModpack()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "shippingbox.fill")
                                .font(.system(size: 12))
                            Text(L.s("nearby_send_full"))
                                .font(.stardew(size: 14))
                        }
                        .foregroundStyle(Color.stardewBlue)
                    }
                    .buttonStyle(.plain)
                    .help(L.s("nearby_send_full_help"))
                }
            } else if peerService.receivedModpack != nil {
                // They sent theirs too — jump to results
                Button {
                    peerService.connectionState = .received
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 12))
                        Text(L.s("nearby_compare"))
                            .font(.stardew(size: 16))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.stardewBlue)
                    )
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(Color.stardewGreen)
                    Text(L.s("nearby_sent"))
                        .font(.stardew(size: 16))
                        .foregroundStyle(Color.stardewGreen)
                    Text(L.s("nearby_waiting"))
                        .font(.stardew(size: 13))
                        .foregroundStyle(Color.textMuted)
                }
            }
        }
    }

    private var sendProfileButton: some View {
        Button {
            if let selectedModpack {
                hasSent = peerService.sendModpack(ShareableModpack.from(appState.resolvedProfile(selectedModpack)))
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 12))
                Text(L.s("nearby_send"))
                    .font(.stardew(size: 16))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.stardewGreen)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Results State

    @ViewBuilder
    private var resultsView: some View {
        if let selectedModpack, let theirModpack = peerService.receivedModpack {
            let myModpack = appState.resolvedProfile(selectedModpack)
            let myMods = Set(myModpack.entries.filter(\.isEnabled).map { $0.uniqueID.lowercased() })
            let theirMods = Set(theirModpack.mods.map { $0.uniqueID.lowercased() })
            let inBoth = myMods.intersection(theirMods)
            let onlyMine = myMods.subtracting(theirMods)
            let onlyTheirs = theirMods.subtracting(myMods)

            VStack(spacing: 12) {
                if !hasSent, peerService.connectedPeer != nil { sendProfileButton }
                if onlyMine.isEmpty && onlyTheirs.isEmpty {
                    // Perfect match
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(Color.stardewGreen)
                        Text(L.s("nearby_perfect_match"))
                            .font(.stardew(size: 20))
                            .foregroundStyle(Color.stardewGreen)
                        Text(L.s("nearby_all_match", inBoth.count))
                            .font(.stardew(size: 14))
                            .foregroundStyle(Color.textMuted)
                    }
                } else {
                    // Mismatch summary
                    HStack(spacing: 20) {
                        Label(L.s("nearby_shared", inBoth.count), systemImage: "checkmark.circle")
                            .foregroundStyle(Color.stardewGreen)
                        Label(L.s("nearby_only_you", onlyMine.count), systemImage: "person")
                            .foregroundStyle(Color.stardewOrange)
                        Label(L.s("nearby_only_them", onlyTheirs.count), systemImage: "person.2")
                            .foregroundStyle(Color.stardewBlue)
                    }
                    .font(.stardew(size: 13))

                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            if !onlyMine.isEmpty {
                                sectionHeader(L.s("nearby_you_have"), color: .stardewOrange)
                                ForEach(sortedNames(ids: onlyMine, myEntries: myModpack.entries, theirMods: theirModpack.mods), id: \.self) { name in
                                    modRow(name, color: .stardewOrange)
                                }

                                // Send missing mods button
                                Button {
                                    sendMissingMods(ids: onlyMine, from: myModpack)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "paperplane.fill")
                                            .font(.system(size: 11))
                                        Text(L.s("nearby_send_missing", onlyMine.count))
                                            .font(.stardew(size: 14))
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(Color.stardewGreen)
                                    )
                                }
                                .buttonStyle(.plain)
                                .padding(.top, 6)
                            }
                            if !onlyTheirs.isEmpty {
                                sectionHeader(L.s("nearby_they_have"), color: .stardewBlue)
                                ForEach(sortedNames(ids: onlyTheirs, myEntries: myModpack.entries, theirMods: theirModpack.mods), id: \.self) { name in
                                    modRow(name, color: .stardewBlue)
                                }

                                Text(L.s("nearby_ask_friend"))
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.textMuted.opacity(0.7))
                                    .padding(.top, 4)
                            }
                            if !inBoth.isEmpty {
                                sectionHeader(L.s("nearby_matched", inBoth.count), color: .stardewGreen)
                                ForEach(sortedNames(ids: inBoth, myEntries: myModpack.entries, theirMods: theirModpack.mods), id: \.self) { name in
                                    modRow(name, color: .stardewGreen)
                                }
                            }
                        }
                        .padding(.horizontal, 8)
                    }
                }
            }
        }
    }

    // MARK: - Transfer Progress View

    private var transferView: some View {
        VStack(spacing: 20) {
            switch peerService.transferState {
            case .zipping:
                VStack(spacing: 12) {
                    ProgressView()
                    Text(L.s("nearby_preparing"))
                        .font(.stardew(size: 16))
                        .foregroundStyle(Color.textMuted)
                }

            case .sending:
                VStack(spacing: 16) {
                    Text(L.s("nearby_sending"))
                        .font(.stardew(size: 18))
                        .foregroundStyle(Color.textDark)
                    StardewProgressBar(
                        progress: peerService.transferProgress,
                        label: "\(Int(peerService.transferProgress * 100))%"
                    )
                    Text(L.s("nearby_keep_near"))
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted.opacity(0.7))
                }

            case .receiving:
                VStack(spacing: 16) {
                    Text(L.s("nearby_receiving"))
                        .font(.stardew(size: 18))
                        .foregroundStyle(Color.textDark)
                    StardewProgressBar(
                        progress: peerService.transferProgress,
                        label: "\(Int(peerService.transferProgress * 100))%"
                    )
                    Text(L.s("nearby_keep_near"))
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted.opacity(0.7))
                }

            case .importing:
                VStack(spacing: 12) {
                    ProgressView()
                    Text(L.s("nearby_importing"))
                        .font(.stardew(size: 16))
                        .foregroundStyle(Color.textMuted)
                }

            case .complete(let count):
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(Color.stardewGreen)
                    Text(L.s("nearby_transfer_done"))
                        .font(.stardew(size: 20))
                        .foregroundStyle(Color.stardewGreen)
                    if count > 0 {
                        Text(L.s("nearby_mods_imported"))
                            .font(.stardew(size: 14))
                            .foregroundStyle(Color.textMuted)
                    } else {
                        Text(L.s("nearby_mods_sent"))
                            .font(.stardew(size: 14))
                            .foregroundStyle(Color.textMuted)
                    }
                }

            case .error(let message):
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(Color.stardewRed)
                    Text(L.s("nearby_transfer_failed"))
                        .font(.stardew(size: 20))
                        .foregroundStyle(Color.stardewRed)
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.textMuted)
                        .multilineTextAlignment(.center)
                }

            case .idle:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Transfer Actions

    private func sendMissingMods(ids: Set<String>, from modpack: Modpack) {
        let modsToSend = dedupedMods(matching: ids)
        guard !modsToSend.isEmpty else { return }
        zipAndSend(modsToSend)
    }

    /// One instance per uniqueID, preferring the enabled copy when duplicates exist
    private func dedupedMods(matching ids: Set<String>) -> [Mod] {
        let grouped = Dictionary(grouping: appState.mods.filter { ids.contains($0.id.lowercased()) && !$0.isBuiltIn }, by: { $0.id.lowercased() })
        return grouped.values.compactMap { $0.first(where: \.isEnabled) ?? $0.first }
    }

    private func sendFullModpack() {
        guard let selectedModpack else { return }
        let modpack = appState.resolvedProfile(selectedModpack)

        // Always send metadata first so receiver gets the enable/disable config
        let shareable = ShareableModpack.from(modpack)
        guard peerService.sendModpack(shareable) else { return }
        hasSent = true

        let enabledIDs = Set(modpack.entries.filter(\.isEnabled).map { $0.uniqueID.lowercased() })

        // If we know what the receiver has, only send what they're missing
        let idsToSend: Set<String>
        if let theirModpack = peerService.receivedModpack {
            let theirIDs = Set(theirModpack.mods.map { $0.uniqueID.lowercased() })
            idsToSend = enabledIDs.subtracting(theirIDs)
        } else {
            idsToSend = enabledIDs
        }

        let modsToSend = dedupedMods(matching: idsToSend)
        guard !modsToSend.isEmpty else {
            // They already have everything, just show complete
            peerService.transferState = .complete(0)
            return
        }
        zipAndSend(modsToSend)
    }

    private func zipAndSend(_ mods: [Mod]) {
        peerService.transferState = .zipping

        // Capture folder info for background thread (avoid sending Mod across threads)
        let modFolders = mods.map { (folderName: $0.folderName, folderURL: $0.folderURL, subfolder: $0.subfolder) }

        Task {
            do {
                let zipURL = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
                    DispatchQueue.global(qos: .userInitiated).async {
                        do {
                            let url = try ModpackService.zipModFolders(modFolders)
                            continuation.resume(returning: url)
                        } catch {
                            continuation.resume(throwing: error)
                        }
                    }
                }
                peerService.sendMods(zipURL: zipURL)
            } catch {
                peerService.transferState = .error("Failed to prepare mods: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Received Mods Consent

    /// User approved the incoming mods: import the staged zip, then apply the
    /// existing received-modpack handling.
    private func confirmInstallReceivedMods() {
        guard let zipURL = receivedZipURL else {
            resetReceivedState()
            return
        }
        let received = peerService.receivedModpack
        resetReceivedState()
        peerService.transferState = .importing
        Task {
            defer { try? FileManager.default.removeItem(at: zipURL) }
            let result = await appState.installReceivedArchive(zipURL, profile: received)
            if let first = result.failures.first {
                peerService.transferState = .error(first.reason)
            } else {
                peerService.transferState = .complete(result.mods.count)
            }
        }
    }

    /// User declined: discard the staged zip and clear the transfer state.
    private func cancelReceivedMods() {
        if let zipURL = receivedZipURL {
            try? FileManager.default.removeItem(at: zipURL)
        }
        peerService.transferState = .idle
        resetReceivedState()
    }

    private func resetReceivedState() {
        receivedZipURL = nil
        receivedModNames = []
        receivedInstalledNames = []
        showReceivedConfirmation = false
    }

    // MARK: - Helpers

    private func sortedNames(ids: Set<String>, myEntries: [ModpackEntry], theirMods: [ShareableModpack.ShareableModpackMod]) -> [String] {
        let myMap = Dictionary(myEntries.map { ($0.uniqueID.lowercased(), $0.name) }, uniquingKeysWith: { a, _ in a })
        let theirMap = Dictionary(theirMods.map { ($0.uniqueID.lowercased(), $0.name) }, uniquingKeysWith: { a, _ in a })
        return ids.map { myMap[$0] ?? theirMap[$0] ?? $0 }.sorted()
    }

    @ViewBuilder
    private func sectionHeader(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.stardew(size: 13))
            .foregroundStyle(color)
            .padding(.top, 8)
            .padding(.bottom, 2)
    }

    @ViewBuilder
    private func modRow(_ name: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(name)
                .font(.system(size: 12))
                .foregroundStyle(Color.textDark)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Progress Bar

private struct StardewProgressBar: View {
    let progress: Double
    let label: String

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    // Track
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.parchmentAlt)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.frameBorder, lineWidth: 2)
                        )

                    // Fill
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.stardewGreen)
                        .frame(width: max(0, (geo.size.width - 4) * progress))
                        .padding(2)
                        .animation(.easeInOut(duration: 0.3), value: progress)
                }
            }
            .frame(height: 24)
            .frame(maxWidth: 350)

            Text(label)
                .font(.stardew(size: 16))
                .foregroundStyle(Color.textMedium)
        }
    }
}

// MARK: - Received Mods Confirmation

/// Consent sheet shown before installing mods pushed by a nearby peer. Mirrors
/// the NXM picker tone: nothing installs until the user taps Install.
private struct ReceivedModsConfirmationSheet: View {
    let modNames: [String]
    let installedNames: Set<String>
    let onInstall: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 32))
                .foregroundStyle(Color.stardewBlue)

            Text("Install Received Mods?")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.textDark)

            Text("A nearby player sent \(modNames.count) mod\(modNames.count == 1 ? "" : "s"). Nothing is installed until you choose Install.")
                .font(.system(size: 13))
                .foregroundStyle(Color.textMedium)
                .multilineTextAlignment(.center)
                .lineLimit(3)

            Color.stardewDivider.opacity(0.3).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(modNames.enumerated()), id: \.offset) { _, name in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(installedNames.contains(name) ? Color.stardewOrange : Color.stardewGreen)
                                .frame(width: 8, height: 8)
                            Text(name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Color.textDark)
                            Spacer()
                            if installedNames.contains(name) {
                                Text("Already installed")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.stardewOrange)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.parchmentAlt)
                        )
                    }
                }
            }
            .frame(maxHeight: 250)

            Color.stardewDivider.opacity(0.3).frame(height: 1)

            HStack(spacing: 12) {
                Button(action: onCancel) {
                    Text(L.s("common_cancel"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.textMuted)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.frameBorder, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button(action: onInstall) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 12))
                        Text("Install")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.stardewGreen)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(24)
        .frame(width: 420)
        .background(Color.parchment)
    }
}
