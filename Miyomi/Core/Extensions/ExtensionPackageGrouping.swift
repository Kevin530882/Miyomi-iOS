import Foundation

enum ExtensionPackageGrouping {
    static func needsUpdate(_ entries: [ExtensionEntry]) -> Bool {
        entries.contains(where: \.hasCompatibleUpdate) ||
        (entries.contains(where: \.installed) && entries.contains { !$0.installed })
    }

    static func groups(_ entries: [ExtensionEntry]) -> [[ExtensionEntry]] {
        Dictionary(grouping: entries, by: \.packageIdentity).values.map {
            $0.sorted { $0.pkg < $1.pkg }
        }.sorted { $0[0].name.localizedCaseInsensitiveCompare($1[0].name) == .orderedAscending }
    }
}

extension AppStore {
    func extensionPackageMembers(_ ext: ExtensionEntry) -> [ExtensionEntry] {
        extensions.filter { $0.packageIdentity == ext.packageIdentity }.sorted { $0.pkg < $1.pkg }
    }

    func extensionPackageLanguage(_ ext: ExtensionEntry) -> String {
        let members = extensionPackageMembers(ext)
        return members.count > 1 ? "Multi · \(members.count) sources" : ext.language.uppercased()
    }

    func uninstallExtensionPackage(_ ext: ExtensionEntry) {
        for member in extensionPackageMembers(ext) { uninstallExtension(member) }
    }
}
