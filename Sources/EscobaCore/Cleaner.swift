import Foundation

public struct BasketItem: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let paths: [String]
    public let size: Int64
    public let contentsOnly: Bool
    public let disposal: Disposal

    public init(id: String, title: String, detail: String, paths: [String], size: Int64, contentsOnly: Bool, disposal: Disposal) {
        self.id = id; self.title = title; self.detail = detail; self.paths = paths
        self.size = size; self.contentsOnly = contentsOnly; self.disposal = disposal
    }
}

public struct CleanOutcome: Sendable {
    public var deleted: Int64 = 0
    public var trashed: Int64 = 0
    public var trashEmptied = false
    public var errors: [String] = []
    public var donePaths: [String] = []
    public var clearedPaths: [String] = []
    public init() {}
}

public enum Cleaner {
    /// Carpetas que la app nunca borra enteras, pase lo que pase.
    private static func isProtected(_ path: String) -> Bool {
        let home = NSHomeDirectory()
        let clean = normalize(path)
        let forbidden: Set<String> = [
            "/", "/Users", "/Applications", "/Library", "/System", home,
            home + "/Library", home + "/Documents", home + "/Desktop", home + "/Downloads",
            home + "/Pictures", home + "/Music", home + "/Movies", home + "/Library/Application Support",
        ]
        if forbidden.contains(clean) { return true }
        return !(clean.hasPrefix(home + "/") || clean.hasPrefix("/Applications/") || clean.hasPrefix("/Users/Shared/"))
    }

    public static func normalize(_ path: String) -> String {
        var p = (path as NSString).standardizingPath
        if p.hasPrefix("/System/Volumes/Data/") { p = String(p.dropFirst("/System/Volumes/Data".count)) }
        return p
    }

    public static func perform(_ items: [BasketItem], progress: (String) -> Void) -> CleanOutcome {
        var outcome = CleanOutcome()
        let fm = FileManager.default

        for item in items {
            progress(item.title)
            if item.disposal == .emptyTrash {
                if emptyTrash() {
                    outcome.trashEmptied = true
                    outcome.deleted += item.size
                    outcome.clearedPaths.append(contentsOf: item.paths)
                } else {
                    outcome.errors.append("No se pudo vaciar la Papelera. Se puede vaciar desde el Finder.")
                }
                continue
            }
            for path in item.paths {
                let targets: [String]
                if item.contentsOnly {
                    targets = ((try? fm.contentsOfDirectory(atPath: path)) ?? []).map { path + "/" + $0 }
                } else {
                    if isProtected(path) {
                        outcome.errors.append("\(Fmt.tilde(path)): carpeta protegida, no se toca.")
                        continue
                    }
                    targets = [path]
                }
                var failed = 0
                var freed: Int64 = 0
                for target in targets {
                    let before = item.contentsOnly || item.paths.count > 1 ? DiskScanner.quickSize(target) : item.size
                    do {
                        if item.disposal == .trash {
                            try fm.trashItem(at: URL(fileURLWithPath: target), resultingItemURL: nil)
                        } else {
                            try fm.removeItem(atPath: target)
                        }
                        freed += before
                    } catch {
                        failed += 1
                    }
                }
                if item.disposal == .trash { outcome.trashed += freed } else { outcome.deleted += freed }
                if failed == 0 {
                    if item.contentsOnly { outcome.clearedPaths.append(path) } else { outcome.donePaths.append(path) }
                } else if item.contentsOnly {
                    outcome.clearedPaths.append(path)
                    outcome.errors.append("\(Fmt.tilde(path)): \(failed) elementos en uso quedaron sin borrar.")
                } else {
                    outcome.errors.append("\(Fmt.tilde(path)): no se pudo borrar (en uso o sin permiso).")
                }
            }
        }
        return outcome
    }

    private static func emptyTrash() -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = ["-e", "tell application \"Finder\" to empty trash"]
        task.standardError = Pipe()
        task.standardOutput = Pipe()
        do {
            try task.run()
            task.waitUntilExit()
            return task.terminationStatus == 0
        } catch {
            return false
        }
    }
}

public enum Permissions {
    /// Verdadero si macOS ya le dio a la app «Acceso total al disco».
    /// La base de permisos del sistema solo se puede abrir con ese acceso.
    public static func hasFullDiskAccess() -> Bool {
        for path in [NSHomeDirectory() + "/Library/Application Support/com.apple.TCC/TCC.db",
                     "/Library/Application Support/com.apple.TCC/TCC.db"] {
            let fd = open(path, O_RDONLY)
            if fd >= 0 { close(fd); return true }
        }
        return false
    }
}

public enum Disk {
    public static func capacity() -> (total: Int64, free: Int64) {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        return (Int64(values?.volumeTotalCapacity ?? 0), values?.volumeAvailableCapacityForImportantUsage ?? 0)
    }
}
