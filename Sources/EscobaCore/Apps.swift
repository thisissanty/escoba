import Foundation

public struct AppInfo: Identifiable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let bundleID: String
    public let size: Int64
    public let lastUsed: Date?
    public let leftovers: [String]
    public let leftoverSize: Int64
    public var total: Int64 { size + leftoverSize }
}

public enum AppCatalog {
    public static func list(cancel: CancelFlag) -> [AppInfo] {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        var bundles: [String] = []
        for folder in ["/Applications", home + "/Applications"] {
            for entry in (try? fm.contentsOfDirectory(atPath: folder)) ?? [] {
                let path = folder + "/" + entry
                if entry.hasSuffix(".app") {
                    bundles.append(path)
                } else if !entry.hasPrefix("."), let inner = try? fm.contentsOfDirectory(atPath: path) {
                    bundles.append(contentsOf: inner.filter { $0.hasSuffix(".app") }.map { path + "/" + $0 })
                }
            }
        }
        let myself = Bundle.main.bundlePath
        var out: [AppInfo] = []
        for path in bundles where path != myself {
            if cancel.isCancelled { return out }
            guard let bundle = Bundle(path: path), let id = bundle.bundleIdentifier, !id.hasPrefix("com.apple.") else { continue }
            let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
            let left = leftovers(bundleID: id, name: name, home: home)
            let used = NSMetadataItem(url: URL(fileURLWithPath: path))?
                .value(forAttribute: "kMDItemLastUsedDate") as? Date
            out.append(AppInfo(
                name: name, path: path, bundleID: id, size: DiskScanner.quickSize(path), lastUsed: used,
                leftovers: left, leftoverSize: left.reduce(0) { $0 + DiskScanner.quickSize($1) }))
        }
        return out.sorted { $0.total > $1.total }
    }

    /// Carpetas que la app deja repartidas por la Biblioteca.
    static func leftovers(bundleID: String, name: String, home: String) -> [String] {
        let fm = FileManager.default
        let lib = home + "/Library/"
        var candidates = [
            "Application Support/\(bundleID)", "Application Support/\(name)",
            "Caches/\(bundleID)", "Caches/\(name)", "Containers/\(bundleID)",
            "Preferences/\(bundleID).plist", "Saved Application State/\(bundleID).savedState",
            "Logs/\(name)", "Logs/\(bundleID)", "HTTPStorages/\(bundleID)", "WebKit/\(bundleID)",
            "Application Scripts/\(bundleID)", "Cookies/\(bundleID).binarycookies",
        ].map { lib + $0 }
        if let groups = try? fm.contentsOfDirectory(atPath: lib + "Group Containers") {
            candidates += groups.filter { $0.hasSuffix(bundleID) }.map { lib + "Group Containers/" + $0 }
        }
        // Un nombre genérico («Support», «Data») no alcanza para atribuirle una carpeta.
        let generic = name.count < 4
        return candidates.filter { path in
            if generic, (path as NSString).lastPathComponent == name { return false }
            return fm.fileExists(atPath: path)
        }
    }
}
