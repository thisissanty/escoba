import CryptoKit
import Foundation

public struct DupGroup: Identifiable, Sendable {
    public let id: String
    public let size: Int64
    public let paths: [String]
    public init(id: String, size: Int64, paths: [String]) { self.id = id; self.size = size; self.paths = paths }
    /// Lo que se recupera dejando una sola copia.
    public var wasted: Int64 { size * Int64(paths.count - 1) }
}

public enum Duplicates {
    /// Compara por tamaño, después por una muestra y al final por el contenido completo.
    public static func find(
        files: [(path: String, size: Int64)], cancel: CancelFlag,
        progress: (_ done: Int, _ total: Int) -> Void
    ) -> [DupGroup] {
        var bySize: [Int64: [String]] = [:]
        for file in files { bySize[file.size, default: []].append(file.path) }
        let candidates = bySize.filter { $0.value.count > 1 }

        var sampled: [String: [String]] = [:]
        var sizes: [String: Int64] = [:]
        for (size, paths) in candidates {
            for path in paths {
                if cancel.isCancelled { return [] }
                guard let digest = sample(path, size: size) else { continue }
                let key = "\(size):\(digest)"
                sampled[key, default: []].append(path)
                sizes[key] = size
            }
        }
        let second = sampled.filter { $0.value.count > 1 }
        let total = second.reduce(0) { $0 + $1.value.count }
        var done = 0
        var groups: [DupGroup] = []
        for (key, paths) in second {
            var byHash: [String: [String]] = [:]
            for path in paths {
                if cancel.isCancelled { return [] }
                if let digest = full(path, cancel: cancel) { byHash[digest, default: []].append(path) }
                done += 1
                progress(done, total)
            }
            for (digest, same) in byHash where same.count > 1 {
                groups.append(DupGroup(id: digest, size: sizes[key] ?? 0, paths: same.sorted()))
            }
        }
        return groups.sorted { $0.wasted > $1.wasted }
    }

    private static func sample(_ path: String, size: Int64) -> String? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        let chunk = 128 * 1024
        let logical = (try? handle.seekToEnd()) ?? 0
        for offset in [0, logical / 2, logical > UInt64(chunk) ? logical - UInt64(chunk) : 0] {
            try? handle.seek(toOffset: offset)
            if let data = try? handle.read(upToCount: chunk) { hasher.update(data: data) }
        }
        return "\(logical)-" + hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func full(_ path: String, cancel: CancelFlag) -> String? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            if cancel.isCancelled { return nil }
            let data = autoreleasepool { try? handle.read(upToCount: 4 * 1024 * 1024) }
            guard let data, !data.isEmpty else { break }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
