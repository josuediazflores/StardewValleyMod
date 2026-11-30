import Foundation

/// Version ordering for SMAPI mod manifests, including short versions and unofficial releases.
/// https://github.com/Pathoschild/SMAPI/blob/4.5.2/src/SMAPI.Toolkit/SemanticVersion.cs
struct SMAPIModVersion {
    private let core: [Int32]
    private let prerelease: [Substring]

    private init?(_ value: String) {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #/([0-9]+\.[0-9]+(?:\.[0-9]+)?)(?:-([A-Za-z0-9]+(?:[.-][A-Za-z0-9]+)*[.-]?))?(?:\+[A-Za-z0-9]+(?:[.-][A-Za-z0-9]+)*[.-]?)?/#
        guard let match = text.wholeMatch(of: pattern) else { return nil }

        var numbers: [Int32] = []
        for field in match.1.split(separator: ".") {
            guard let value = Int32(field), field == "0" || field.first != "0" else { return nil }
            numbers.append(value)
        }
        if numbers.count == 2 { numbers.append(0) }
        guard numbers.contains(where: { $0 > 0 }) else { return nil }
        core = numbers
        prerelease = match.2?.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "-" || $0 == "." }) ?? []
    }

    static func satisfies(installed: String, minimum: String) -> Bool {
        guard let actual = Self(installed), let required = Self(minimum) else { return false }
        if actual.core != required.core {
            return required.core.lexicographicallyPrecedes(actual.core)
        }
        if actual.prerelease.isEmpty { return true }
        if required.prerelease.isEmpty { return false }

        for (need, have) in zip(required.prerelease, actual.prerelease) where need != have {
            if have.lowercased() == "unofficial" { return false }
            if need.lowercased() == "unofficial" { return true }
            if let wanted = Int32(need), let found = Int32(have) { return wanted <= found }
            return need.lowercased() <= have.lowercased()
        }
        return actual.prerelease.count >= required.prerelease.count
    }
}
