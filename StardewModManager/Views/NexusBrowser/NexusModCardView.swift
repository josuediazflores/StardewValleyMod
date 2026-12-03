import SwiftUI

struct NexusModCardView: View {
    let mod: NexusModInfo
    var isInstalled: Bool = false
    var isLikelyModpack: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            thumbnail
            VStack(alignment: .leading, spacing: 7) {
                Text(mod.displayName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.textDark)
                    .lineLimit(2)
                if let author = mod.author, !author.isEmpty {
                    Label(author, systemImage: "person")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.textMedium)
                        .lineLimit(1)
                }
                if let summary = mod.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.textDark)
                        .lineLimit(2, reservesSpace: true)
                }
                if mod.updatedAt != nil || mod.createdAt != nil || mod.modDownloads != nil || mod.endorsementCount != nil {
                    Divider().overlay(Color.stardewDivider)
                    HStack(spacing: 10) {
                        if let date = L.formatISO(mod.updatedAt) ?? L.formatISO(mod.createdAt) {
                            Label(date, systemImage: "clock")
                        }
                        Spacer(minLength: 0)
                        if let downloads = mod.modDownloads {
                            Label(formatNumber(downloads), systemImage: "arrow.down.circle")
                        }
                        if let endorsements = mod.endorsementCount {
                            Label(formatNumber(endorsements), systemImage: "hand.thumbsup")
                        }
                    }
                    .lineLimit(1)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.textMedium)
                }
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.parchmentAlt)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.cardBorder, lineWidth: 1) }
    }

    private var thumbnail: some View {
        let url = mod.pictureUrl.flatMap { $0.isEmpty ? nil : URL(string: $0) }
        return Color.parchmentHeader
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .frame(maxHeight: url == nil ? 64 : nil)
            .frame(maxWidth: .infinity)
            .background(Color.parchmentHeader)
            .overlay {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        JunimoIcon(name: "Junimo_Green", size: 26)
                            .accessibilityHidden(true)
                    }
                }
            }
            .clipped()
            .overlay(alignment: .topLeading) {
                HStack(spacing: 6) {
                    if isLikelyModpack {
                        Text(L.s("nexus_modpack"))
                            .foregroundStyle(Color.textDark)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Color.parchment, in: Capsule())
                    }
                    if isInstalled {
                        Label(L.s("nexus_installed"), systemImage: "checkmark")
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Color.actionFill, in: Capsule())
                    }
                }
                .font(.system(size: 11, weight: .semibold))
                .padding(8)
            }
    }

    private func formatNumber(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
        if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1_000) }
        return "\(n)"
    }
}
