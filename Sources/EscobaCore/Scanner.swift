import Foundation

/// Carpeta o archivo grande dentro del árbol escaneado.
public final class Node: Identifiable {
    public static let windows = [7, 30, 90]

    public let name: String
    public weak var parent: Node?
    public let isDir: Bool
    public var size: Int64 = 0
    public var r0: Int64 = 0
    public var r1: Int64 = 0
    public var r2: Int64 = 0
    public var mtime: Int = 0
    public var files: Int = 0
    public var children: [Node] = []
    public var isPackage = false
    public var denied = false

    public init(name: String, parent: Node?, isDir: Bool) {
        self.name = name
        self.parent = parent
        self.isDir = isDir
    }

    public var id: ObjectIdentifier { ObjectIdentifier(self) }

    public var path: String {
        guard let parent else { return name }
        let base = parent.path
        return base.hasSuffix("/") ? base + name : base + "/" + name
    }

    /// Bytes creados o modificados dentro de la ventana (0 = 7 días, 1 = 30, 2 = 90).
    public func recent(_ window: Int) -> Int64 {
        switch window {
        case 0: return r0
        case 1: return r1
        default: return r2
        }
    }

    public var canDrill: Bool { isDir && !isPackage && !children.isEmpty }

    /// Espacio de archivos chicos y carpetas mínimas que no tienen nodo propio.
    public var looseSize: Int64 { max(0, size - children.reduce(0) { $0 + $1.size }) }

    public func child(named: String) -> Node? { children.first { $0.name == named } }

    /// Busca un nodo por ruta absoluta. Solo tiene sentido llamarlo sobre la raíz.
    public func find(path: String) -> Node? {
        if path == name { return self }
        let prefix = name.hasSuffix("/") ? name : name + "/"
        guard path.hasPrefix(prefix) else { return nil }
        var node = self
        for part in path.dropFirst(prefix.count).split(separator: "/") {
            guard let next = node.child(named: String(part)) else { return nil }
            node = next
        }
        return node
    }

    /// Quita el nodo del árbol y descuenta su peso de todos los ancestros.
    public func detach() {
        guard let parent else { return }
        parent.children.removeAll { $0 === self }
        subtractFromAncestors(size: size, r0: r0, r1: r1, r2: r2, files: files)
        self.parent = nil
    }

    /// Vacía el nodo (para «borrar el contenido, dejar la carpeta»).
    public func clearContents() {
        subtractFromAncestors(size: size, r0: r0, r1: r1, r2: r2, files: files)
        size = 0; r0 = 0; r1 = 0; r2 = 0; files = 0
        children = []
    }

    private func subtractFromAncestors(size: Int64, r0: Int64, r1: Int64, r2: Int64, files: Int) {
        var cursor = parent
        while let n = cursor {
            n.size -= size; n.r0 -= r0; n.r1 -= r1; n.r2 -= r2; n.files -= files
            cursor = n.parent
        }
    }
}

public final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    public init() {}
    public func cancel() { lock.lock(); value = true; lock.unlock() }
    public var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return value }
}

/// Recorre una carpeta con llamadas POSIX y arma un árbol liviano:
/// todas las carpetas con peso y los archivos de 20 MB o más.
public final class DiskScanner {
    public var onProgress: ((_ files: Int, _ bytes: Int64, _ path: String) -> Void)?
    public var cancel = CancelFlag()
    public private(set) var deniedPaths: [String] = []
    public var keepThreshold: Int64 = 256 * 1024
    public var bigFile: Int64 = 20 * 1024 * 1024

    private var seenInodes = Set<UInt64>()
    private var rootDev: dev_t = 0
    private var cuts: [Int] = [0, 0, 0]
    private var fileCount = 0
    private var byteCount: Int64 = 0

    private static let packageExtensions: Set<String> = [
        "app", "photoslibrary", "bundle", "framework", "imovielibrary", "musiclibrary",
        "fcpbundle", "logicx", "band", "rtfd", "xcodeproj", "xcworkspace", "plugin",
        "kext", "appex", "tvlibrary", "aplibrary", "photolibrary", "lproj", "xcarchive",
    ]

    public init() {}

    public func scan(_ rootPath: String) -> Node {
        let resolved = URL(fileURLWithPath: rootPath).resolvingSymlinksInPath().path
        var st = stat()
        stat(resolved, &st)
        rootDev = st.st_dev
        let now = Int(Date().timeIntervalSince1970)
        cuts = Node.windows.map { now - $0 * 86_400 }
        let root = Node(name: resolved, parent: nil, isDir: true)
        walk(resolved, root)
        root.children.sort { $0.size > $1.size }
        return root
    }

    /// Peso total de una ruta, sin conservar el árbol.
    public static func quickSize(_ path: String) -> Int64 {
        var st = stat()
        guard lstat(path, &st) == 0 else { return 0 }
        if (st.st_mode & S_IFMT) != S_IFDIR { return Int64(st.st_blocks) * 512 }
        let scanner = DiskScanner()
        scanner.keepThreshold = .max
        scanner.bigFile = .max
        return scanner.scan(path).size
    }

    private func walk(_ path: String, _ node: Node) {
        guard let dir = opendir(path) else {
            if errno == EPERM || errno == EACCES {
                node.denied = true
                deniedPaths.append(path)
            }
            return
        }
        defer { closedir(dir) }
        let fd = dirfd(dir)

        while let entry = readdir(dir) {
            if cancel.isCancelled { return }
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) {
                    String(cString: $0)
                }
            }
            if name == "." || name == ".." { continue }
            var st = stat()
            if fstatat(fd, name, &st, AT_SYMLINK_NOFOLLOW) != 0 { continue }
            let type = st.st_mode & S_IFMT

            if type == S_IFDIR {
                // No cruzar a otros volúmenes ni forzar la descarga de carpetas en la nube.
                if st.st_dev != rootDev { continue }
                if st.st_flags & 0x4000_0000 != 0 { continue }
                let child = Node(name: name, parent: node, isDir: true)
                walk(path + "/" + name, child)
                if Self.packageExtensions.contains((name as NSString).pathExtension.lowercased()) {
                    child.isPackage = true
                    child.children = []
                } else {
                    child.children.sort { $0.size > $1.size }
                }
                node.size += child.size
                node.r0 += child.r0; node.r1 += child.r1; node.r2 += child.r2
                node.files += child.files
                if child.mtime > node.mtime { node.mtime = child.mtime }
                if child.size >= keepThreshold || child.denied {
                    node.children.append(child)
                }
            } else if type == S_IFREG {
                if st.st_nlink > 1, !seenInodes.insert(UInt64(st.st_ino)).inserted { continue }
                let bytes = Int64(st.st_blocks) * 512
                let stamp = max(st.st_mtimespec.tv_sec, st.st_birthtimespec.tv_sec)
                let a: Int64 = stamp >= cuts[0] ? bytes : 0
                let b: Int64 = stamp >= cuts[1] ? bytes : 0
                let c: Int64 = stamp >= cuts[2] ? bytes : 0
                node.size += bytes
                node.r0 += a; node.r1 += b; node.r2 += c
                node.files += 1
                if stamp > node.mtime { node.mtime = stamp }
                if bytes >= bigFile {
                    let file = Node(name: name, parent: node, isDir: false)
                    file.size = bytes
                    file.r0 = a; file.r1 = b; file.r2 = c
                    file.mtime = stamp
                    file.files = 1
                    node.children.append(file)
                }
                fileCount += 1
                byteCount += bytes
                if fileCount % 4000 == 0 { onProgress?(fileCount, byteCount, path) }
            }
        }
    }
}
