import Foundation

struct DependencyWarning {
    let modName: String
    let dependentMods: [String]
    let message: String
}

enum DependencyResolver {
    /// Resolves dependencies for all mods and populates their resolvedDependencies.
    static func resolveAll(mods: [Mod]) {
        let lookup = installedByID(mods)
        for mod in mods {
            mod.resolvedDependencies = resolve(mod: mod, lookup: lookup)
        }
    }

    private static func installedByID(_ mods: [Mod]) -> [String: [Mod]] {
        Dictionary(grouping: mods, by: { $0.id.lowercased() })
    }

    private static func resolve(mod: Mod, lookup: [String: [Mod]]) -> [ResolvedDependency] {
        var entries = mod.manifest.dependencies ?? []
        if let parent = mod.manifest.contentPackFor {
            entries.append(ModDependencyEntry(contentPackFor: parent))
        }
        return entries.map { entry in
            let copies = lookup[entry.uniqueID.lowercased()] ?? []
            let enabled = copies.filter(\.isEnabled)
            let status: DependencyStatus
            if enabled.count > 1 {
                // SMAPI skips every enabled copy of a duplicated ID.
                return ResolvedDependency(entry: entry, status: .duplicate, modName: nil)
            } else if let active = enabled.first {
                if let minimum = entry.minimumVersion,
                   !SMAPIModVersion.satisfies(installed: active.manifest.version, minimum: minimum) {
                    status = .versionMismatch(required: minimum, installed: active.manifest.version)
                } else {
                    status = .satisfied
                }
            } else {
                status = copies.isEmpty ? .missing : .disabled
            }
            return ResolvedDependency(entry: entry, status: status, modName: (enabled.first ?? copies.first)?.manifest.name)
        }
    }

    /// Checks what would break if a mod is disabled. Returns warning if other mods depend on it.
    static func checkDisableImpact(mod: Mod, allMods: [Mod]) -> DependencyWarning? {
        let dependents = allMods.filter { otherMod in
            guard otherMod.isEnabled, otherMod.id.caseInsensitiveCompare(mod.id) != .orderedSame else { return false }

            // Check explicit dependencies
            if let deps = otherMod.manifest.dependencies {
                if deps.contains(where: { $0.uniqueID.caseInsensitiveCompare(mod.id) == .orderedSame && $0.isRequired }) {
                    return true
                }
            }

            // Check ContentPackFor
            if otherMod.manifest.contentPackFor?.uniqueID.caseInsensitiveCompare(mod.id) == .orderedSame {
                return true
            }

            return false
        }

        if dependents.isEmpty { return nil }

        let names = dependents.map { $0.manifest.name }
        return DependencyWarning(
            modName: mod.manifest.name,
            dependentMods: names,
            message: "Disabling \"\(mod.manifest.name)\" will affect \(names.count) mod(s) that depend on it:\n\(names.joined(separator: "\n"))"
        )
    }

    static func checkEnableRequirements(mod: Mod, allMods: [Mod]) -> DependencyWarning? {
        warning(for: mod, dependencies: resolve(mod: mod, lookup: installedByID(allMods)))
    }

    static func warning(for mod: Mod) -> DependencyWarning? {
        warning(for: mod, dependencies: mod.resolvedDependencies)
    }

    private static func warning(for mod: Mod, dependencies: [ResolvedDependency]) -> DependencyWarning? {
        let issues = dependencies.filter(\.blocksLoading).compactMap { dependency -> String? in
            guard let detail = dependency.status.issueDescription else { return nil }
            return "\(dependency.modName ?? dependency.entry.uniqueID) (\(detail))"
        }
        guard !issues.isEmpty else { return nil }
        let heading = L.s("dependency_unmet", mod.manifest.name)
        return DependencyWarning(modName: mod.manifest.name, dependentMods: issues,
                                 message: ([heading] + issues).joined(separator: "\n"))
    }
}
