import Foundation

public enum Analysis {
    /// Las carpetas más específicas que explican el crecimiento de la ventana elegida.
    public static func hotspots(root: Node, window: Int) -> [Node] {
        let total = root.recent(window)
        guard total > 0 else { return [] }
        let threshold = max(200 * 1024 * 1024, total / 40)
        var out: [Node] = []

        func visit(_ node: Node, depth: Int) {
            let mine = node.recent(window)
            guard node.canDrill, depth < 8 else { out.append(node); return }
            let significant = node.children.filter { $0.recent(window) >= threshold }
            let covered = significant.reduce(Int64(0)) { $0 + $1.recent(window) }
            // Se baja un nivel solo si los hijos grandes explican casi todo el crecimiento.
            if !significant.isEmpty, covered * 10 >= mine * 6 || node.parent == nil {
                for child in significant { visit(child, depth: depth + 1) }
            } else {
                out.append(node)
            }
        }
        visit(root, depth: 0)
        return out.sorted { $0.recent(window) > $1.recent(window) }
    }

    public static func bigFiles(root: Node, minimum: Int64 = 100 * 1024 * 1024) -> [Node] {
        var out: [Node] = []
        func visit(_ node: Node) {
            for child in node.children {
                if child.isDir { visit(child) } else if child.size >= minimum { out.append(child) }
            }
        }
        visit(root)
        return out.sorted { $0.size > $1.size }
    }

    /// Todos los archivos con nodo propio (20 MB o más), para buscar duplicados.
    public static func allFiles(root: Node) -> [Node] { bigFiles(root: root, minimum: 0) }

    /// Carpetas con ese nombre, sin entrar en las que ya coinciden.
    public static func folders(named target: String, in root: Node, minimum: Int64) -> [Node] {
        var out: [Node] = []
        func visit(_ node: Node) {
            for child in node.children where child.isDir {
                if child.name == target {
                    if child.size >= minimum { out.append(child) }
                } else if child.size >= minimum {
                    visit(child)
                }
            }
        }
        visit(root)
        return out.sorted { $0.size > $1.size }
    }
}

public enum Fmt {
    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        return f
    }()

    public static func bytes(_ value: Int64) -> String { formatter.string(fromByteCount: max(0, value)) }

    public static func ago(_ stamp: Int) -> String {
        guard stamp > 0 else { return "—" }
        let days = max(0, (Int(Date().timeIntervalSince1970) - stamp) / 86_400)
        switch days {
        case 0: return "hoy"
        case 1: return "ayer"
        case 2..<30: return "hace \(days) días"
        case 30..<60: return "hace 1 mes"
        case 60..<365: return "hace \(days / 30) meses"
        case 365..<730: return "hace 1 año"
        default: return "hace \(days / 365) años"
        }
    }

    /// Ruta abreviada con ~ para la carpeta personal.
    public static func tilde(_ path: String) -> String {
        var p = path
        if p.hasPrefix("/System/Volumes/Data/") { p = String(p.dropFirst("/System/Volumes/Data".count)) }
        let home = NSHomeDirectory()
        if p == home { return "~" }
        if p.hasPrefix(home + "/") { return "~" + p.dropFirst(home.count) }
        return p
    }
}
