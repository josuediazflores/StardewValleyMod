import SwiftUI

struct ProfileSwitchPreview: View {
    let plan: ModpackService.ApplyPlan
    @State private var expanded = false

    var body: some View {
        let enableCount = plan.moves.lazy.filter(\.enable).count
        let disableCount = plan.moves.count - enableCount
        VStack(alignment: .leading) {
            if plan.moves.isEmpty && plan.missing.isEmpty {
                Text(L.s("modpack_switch_no_changes"))
            } else {
                DisclosureGroup(isExpanded: $expanded) {
                    if expanded {
                        changeList
                    }
                } label: {
                    Text(L.s("modpack_switch_summary", enableCount, disableCount, plan.missing.count))
                }
            }
        }
        .font(.caption)
        .foregroundStyle(Color.textMedium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var changeList: some View {
        let rows = previewRows
        let content = ForEach(rows) { $0 }
        Group {
            if rows.count <= 9 {
                VStack(alignment: .leading, spacing: 3) { content }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) { content }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: 160)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private var previewRows: [PreviewRow] {
        let enable = plan.moves.filter(\.enable).map { PreviewRow.installed($0.mod) }
        let disable = plan.moves.filter { !$0.enable }.map { PreviewRow.installed($0.mod) }
        let missing = plan.missing.map(PreviewRow.missing)
        func section(_ titleKey: String, _ rows: [PreviewRow]) -> [PreviewRow] {
            rows.isEmpty ? [] : [.heading(titleKey)] + rows
        }
        return section("modpack_enable", enable) + section("modpack_disable", disable) + section("modpack_missing", missing)
    }

    private enum PreviewRow: View, Identifiable {
        case heading(String)
        case installed(Mod)
        case missing(ModpackEntry)

        enum ID: Hashable {
            case heading(String), installed(URL), missing(String)
        }

        var id: ID {
            switch self {
            case .heading(let key): .heading(key)
            case .installed(let mod): .installed(mod.installationFolder)
            case .missing(let entry): .missing(entry.uniqueID)
            }
        }

        var body: some View {
            switch self {
            case .heading(let key):
                Text(L.s(key))
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.textDark)
                    .accessibilityAddTraits(.isHeader)
            case .installed(let mod):
                Text(verbatim: mod.manifest.name).padding(.leading, 12)
            case .missing(let entry):
                Text(verbatim: entry.name.isEmpty ? entry.uniqueID : entry.name).padding(.leading, 12)
            }
        }
    }
}
