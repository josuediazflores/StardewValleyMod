import Foundation

struct ContentPackReference: Decodable, Hashable {
    let uniqueID: String
    let minimumVersion: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let id = try? container.decode(String.self, forKey: .uniqueID) {
            uniqueID = id
        } else {
            uniqueID = try container.decode(String.self, forKey: .uniqueId)
        }
        minimumVersion = try container.decodeIfPresent(ManifestVersionValue.self, forKey: .minimumVersion)?.nonemptyValue
    }

    private enum CodingKeys: String, CodingKey {
        case uniqueID = "UniqueID"
        case uniqueId = "UniqueId"
        case minimumVersion = "MinimumVersion"
    }
}

struct ModDependencyEntry: Decodable, Hashable {
    let uniqueID: String
    let minimumVersion: String?
    let isRequired: Bool

    init(contentPackFor parent: ContentPackReference) {
        uniqueID = parent.uniqueID
        minimumVersion = parent.minimumVersion
        isRequired = true
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if let id = try? container.decode(String.self, forKey: .uniqueID) {
            uniqueID = id
        } else {
            uniqueID = try container.decode(String.self, forKey: .uniqueId)
        }

        minimumVersion = try container.decodeIfPresent(ManifestVersionValue.self, forKey: .minimumVersion)?.nonemptyValue

        if let req = try? container.decode(Bool.self, forKey: .isRequired) {
            isRequired = req
        } else if let req = try? container.decode(Bool.self, forKey: .required) {
            isRequired = req
        } else {
            isRequired = true
        }
    }

    private enum CodingKeys: String, CodingKey {
        case uniqueID = "UniqueID"
        case uniqueId = "UniqueId"
        case minimumVersion = "MinimumVersion"
        case isRequired = "IsRequired"
        case required = "Required"
    }
}

struct ModManifest: Decodable, Hashable {
    let name: String
    let author: String
    let version: String
    let description: String?
    let uniqueID: String
    let entryDll: String?
    let contentPackFor: ContentPackReference?
    let dependencies: [ModDependencyEntry]?
    let updateKeys: [String]?
    let minimumApiVersion: String?
    let minimumGameVersion: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        author = try container.decode(String.self, forKey: .author)
        version = try container.decode(ManifestVersionValue.self, forKey: .version).value
        description = try container.decodeIfPresent(String.self, forKey: .description)

        if let id = try? container.decode(String.self, forKey: .uniqueID) {
            uniqueID = id
        } else {
            uniqueID = try container.decode(String.self, forKey: .uniqueId)
        }

        entryDll = try container.decodeIfPresent(String.self, forKey: .entryDll)
        contentPackFor = try container.decodeIfPresent(ContentPackReference.self, forKey: .contentPackFor)
        dependencies = try container.decodeIfPresent([ModDependencyEntry].self, forKey: .dependencies)
        updateKeys = try container.decodeIfPresent([String].self, forKey: .updateKeys)
        minimumApiVersion = try container.decodeIfPresent(ManifestVersionValue.self, forKey: .minimumApiVersion)?.nonemptyValue
        minimumGameVersion = try container.decodeIfPresent(ManifestVersionValue.self, forKey: .minimumGameVersion)?.nonemptyValue
    }

    private enum CodingKeys: String, CodingKey {
        case name = "Name"
        case author = "Author"
        case version = "Version"
        case description = "Description"
        case uniqueID = "UniqueID"
        case uniqueId = "UniqueId"
        case entryDll = "EntryDll"
        case contentPackFor = "ContentPackFor"
        case dependencies = "Dependencies"
        case updateKeys = "UpdateKeys"
        case minimumApiVersion = "MinimumApiVersion"
        case minimumGameVersion = "MinimumGameVersion"
    }
}

/// Older SMAPI manifests may encode a version as an object instead of a string.
private struct ManifestVersionValue: Decodable {
    let value: String
    var nonemptyValue: String? { value.isEmpty ? nil : value }

    init(from decoder: Decoder) throws {
        if let string = try? decoder.singleValueContainer().decode(String.self) {
            value = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return
        }

        let object = try decoder.container(keyedBy: ObjectKey.self)
        func field<T: Decodable>(_ name: String, as type: T.Type) throws -> T? {
            guard let key = object.allKeys.first(where: { $0.stringValue.caseInsensitiveCompare(name) == .orderedSame })
            else { return nil }
            return try object.decodeIfPresent(type, forKey: key)
        }

        let major = try field("MajorVersion", as: Int32.self) ?? 0
        let minor = try field("MinorVersion", as: Int32.self) ?? 0
        let patch = try field("PatchVersion", as: Int32.self) ?? 0
        let prerelease = try field("PrereleaseTag", as: String.self)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let core = "\(major).\(minor).\(patch)"
        if let prerelease, !prerelease.isEmpty {
            value = "\(core)-\(prerelease)"
        } else {
            value = core
        }
    }

    private struct ObjectKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }
}
