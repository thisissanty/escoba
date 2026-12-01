import AppKit
import Foundation

public enum Disposal: String, Sendable {
    /// Se borra directo: es regenerable.
    case delete
    /// Va a la Papelera: es un archivo del usuario.
    case trash
    /// Vaciar la Papelera.
    case emptyTrash
}

public enum Tier: Sendable {
    case safe
    case review
}

public struct CleanItem: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let paths: [String]
    public let size: Int64
    public let tier: Tier
    public let contentsOnly: Bool
    public let disposal: Disposal
    /// Nombre de la app que conviene cerrar antes, si está abierta.
    public let runningApp: String?
}

public enum CleanCatalog {
    private struct Rule {
        let id: String
        let title: String
        let detail: String
        let paths: [String]
        var tier: Tier = .safe
        var contentsOnly = false
        var bundleIDs: [String] = []
    }

    private static let rules: [Rule] = [
        Rule(id: "logs", title: "Registros de aplicaciones",
             detail: "Historiales de errores y actividad. Solo sirven para diagnosticar fallas.",
             paths: ["Library/Logs"], contentsOnly: true),
        Rule(id: "npm", title: "Caché de npm",
             detail: "Copias de paquetes de Node ya instalados. Se vuelven a bajar solas.",
             paths: [".npm/_cacache"]),
        Rule(id: "bun", title: "Caché de Bun", detail: "Paquetes ya instalados. Se vuelven a bajar solos.",
             paths: [".bun/install/cache"]),
        Rule(id: "pnpm", title: "Almacén de pnpm", detail: "Paquetes compartidos entre proyectos. Se vuelven a bajar al instalar.",
             paths: ["Library/pnpm/store"]),
        Rule(id: "gradle", title: "Caché de Gradle", detail: "Dependencias de proyectos Android y Java. Se vuelven a bajar al compilar.",
             paths: [".gradle/caches"]),
        Rule(id: "cargo", title: "Caché de Cargo", detail: "Paquetes de Rust ya descargados.",
             paths: [".cargo/registry/cache", ".cargo/registry/src"]),
        Rule(id: "derived", title: "Compilaciones de Xcode",
             detail: "Archivos intermedios de cada proyecto. Xcode los rehace al compilar.",
             paths: ["Library/Developer/Xcode/DerivedData", "Library/Developer/CoreSimulator/Caches"],
             bundleIDs: ["com.apple.dt.Xcode"]),
        Rule(id: "chrome-model", title: "Modelo de IA de Chrome",
             detail: "Chrome lo baja por su cuenta para funciones de IA. Si lo necesita, lo baja otra vez.",
             paths: ["Library/Application Support/Google/Chrome/OptGuideOnDeviceModel"]),
        Rule(id: "claude-vm", title: "Máquina virtual de Claude",
             detail: "Entorno aislado de la app de Claude. Se descarga de nuevo cuando hace falta.",
             paths: ["Library/Application Support/Claude/vm_bundles"],
             bundleIDs: ["com.anthropic.claudefordesktop"]),
        Rule(id: "ios-support", title: "Soporte de dispositivos iOS",
             detail: "Símbolos que Xcode copia de cada iPhone conectado. Se regeneran al volver a conectarlo.",
             paths: ["Library/Developer/Xcode/iOS DeviceSupport"], tier: .review),
        Rule(id: "xcode-archives", title: "Archivos de Xcode",
             detail: "Versiones compiladas para publicar. Conviene conservar las que ya están en la tienda.",
             paths: ["Library/Developer/Xcode/Archives"], tier: .review),
        Rule(id: "ios-backups", title: "Copias de seguridad de iPhone y iPad",
             detail: "Respaldos hechos desde esta Mac. Si el dispositivo respalda en iCloud, sobran.",
             paths: ["Library/Application Support/MobileSync/Backup"], tier: .review),
        Rule(id: "ollama", title: "Modelos de Ollama",
             detail: "Modelos de IA locales. Se pueden volver a descargar, pero pesan varios GB cada uno.",
             paths: [".ollama/models"], tier: .review),
        Rule(id: "lmstudio", title: "Modelos de LM Studio",
             detail: "Modelos de IA locales. Se pueden volver a descargar.",
             paths: [".lmstudio/models", ".cache/lm-studio/models"], tier: .review),
        Rule(id: "huggingface", title: "Modelos de Hugging Face",
             detail: "Modelos que bajaron herramientas de IA. Se vuelven a bajar cuando una los pide.",
             paths: [".cache/huggingface"], tier: .review),
    ]

    /// Nombres legibles para las carpetas de caché más comunes.
    private static let friendly: [String: String] = [
        "Google": "Google Chrome", "com.spotify.client": "Spotify", "Homebrew": "Homebrew",
        "ms-playwright": "Navegadores de Playwright", "com.apple.Safari": "Safari",
        "org.mozilla.firefox": "Firefox", "Firefox": "Firefox", "com.microsoft.VSCode": "Visual Studio Code",
        "com.tinyspeck.slackmacgap": "Slack", "com.hnc.Discord": "Discord", "pip": "pip (Python)",
        "Yarn": "Yarn", "CocoaPods": "CocoaPods", "com.apple.dt.Xcode": "Xcode",
        "electron": "Electron", "electron-builder": "Electron Builder", "uv": "uv (Python)",
        "com.adobe.AfterEffects": "After Effects", "Adobe": "Adobe", "com.microsoft.teams2": "Microsoft Teams",
        "com.openai.chat": "ChatGPT", "com.apple.python": "Python", "node-gyp": "node-gyp",
        "typescript": "TypeScript", "go-build": "Go", "JetBrains": "JetBrains",
    ]

    /// Cachés que no se regeneran solos: hay que reinstalar algo. Van a «conviene revisar».
    private static let reviewCaches: Set<String> = ["ms-playwright", "huggingface", "lm-studio", "torch", "whisper"]

    private static let knownSafe: Set<String> = ["uv", "pip", "yarn", "go-build", "node-gyp", "typescript", "fontconfig", "pre-commit", "puppeteer"]

    public static func items(root: Node, home: String) -> [CleanItem] {
        guard let homeNode = root.find(path: home) ?? root.find(path: root.name + home) else { return [] }
        let running = Dictionary(
            NSWorkspace.shared.runningApplications.compactMap { app -> (String, String)? in
                guard let id = app.bundleIdentifier else { return nil }
                return (id, app.localizedName ?? id)
            }, uniquingKeysWith: { a, _ in a })
        var out: [CleanItem] = []

        func node(_ rel: String) -> Node? { homeNode.find(path: homeNode.path + "/" + rel) }

        for rule in rules {
            let nodes = rule.paths.compactMap(node)
            let size = nodes.reduce(Int64(0)) { $0 + $1.size }
            guard size >= 20 * 1024 * 1024 else { continue }
            out.append(CleanItem(
                id: rule.id, title: rule.title, detail: rule.detail, paths: nodes.map(\.path), size: size,
                tier: rule.tier, contentsOnly: rule.contentsOnly, disposal: .delete,
                runningApp: rule.bundleIDs.compactMap { running[$0] }.first))
        }

        // Cachés: una fila por app que pese, el resto agrupado.
        for (rel, label) in [("Library/Caches", "Caché"), (".cache", "Caché")] {
            guard let caches = node(rel) else { continue }
            var rest: [Node] = []
            for child in caches.children {
                if child.name == "huggingface" || child.name == "lm-studio" { continue }
                if child.size >= 100 * 1024 * 1024 {
                    let name = friendly[child.name] ?? prettify(child.name)
                    // En ~/.cache las herramientas guardan también cosas que no rehacen solas.
                    let review = reviewCaches.contains(child.name) || (rel == ".cache" && !knownSafe.contains(child.name))
                    out.append(CleanItem(
                        id: "cache:" + child.path, title: "\(label) de \(name)",
                        detail: review
                            ? "Datos que guardó una herramienta. Suele volver a bajarlos, pero puede pedir reinstalar algo."
                            : "Archivos temporales. La app los vuelve a crear cuando los necesita.",
                        paths: [child.path], size: child.size, tier: review ? .review : .safe,
                        contentsOnly: false, disposal: .delete, runningApp: running[child.name]))
                } else if !reviewCaches.contains(child.name), rel != ".cache" || knownSafe.contains(child.name) {
                    rest.append(child)
                }
            }
            let restSize = rest.reduce(Int64(0)) { $0 + $1.size }
            if restSize >= 20 * 1024 * 1024 {
                out.append(CleanItem(
                    id: "cache-rest:" + rel, title: "Cachés chicos de \(rest.count) apps",
                    detail: "Temporales de apps que pesan menos de 100 MB cada una (\(Fmt.tilde(caches.path))).",
                    paths: rest.map(\.path), size: restSize, tier: .safe, contentsOnly: false,
                    disposal: .delete, runningApp: nil))
            }
        }

        // Cachés internos de apps hechas con Electron o Chromium.
        if let support = node("Library/Application Support") {
            var found: [Node] = []
            var apps = 0
            func collect(_ app: Node, depth: Int) {
                var hit = false
                for child in app.children where child.isDir {
                    if ["Cache", "Code Cache", "GPUCache", "DawnCache", "DawnGraphiteCache", "CachedData"].contains(child.name) {
                        found.append(child); hit = true
                    } else if child.name == "Service Worker", let storage = child.child(named: "CacheStorage") {
                        found.append(storage); hit = true
                    } else if depth < 2, ["Default", "Partitions"].contains(child.name) || child.name.hasPrefix("Profile ") || depth == 1 {
                        collect(child, depth: depth + 1)
                    }
                }
                if hit, depth == 0 { apps += 1 }
            }
            for app in support.children where app.isDir { collect(app, depth: 0) }
            let size = found.reduce(Int64(0)) { $0 + $1.size }
            if size >= 50 * 1024 * 1024 {
                out.append(CleanItem(
                    id: "electron-caches", title: "Cachés internos de apps",
                    detail: "Temporales de apps tipo Slack, Discord, Figma o Claude, guardados fuera de la carpeta de cachés.",
                    paths: found.map(\.path), size: size, tier: .safe, contentsOnly: false,
                    disposal: .delete, runningApp: nil))
            }
        }

        // Papelera.
        if let trash = node(".Trash"), trash.size > 0 || trash.denied {
            out.append(CleanItem(
                id: "trash", title: "Papelera",
                detail: trash.denied
                    ? "macOS no deja medirla sin acceso total al disco, pero se puede vaciar igual."
                    : "Lo que ya se tiró y sigue ocupando lugar. Vaciarla no se puede deshacer.",
                paths: [trash.path], size: trash.size, tier: .review, contentsOnly: true,
                disposal: .emptyTrash, runningApp: nil))
        }

        // Instaladores ya usados en Descargas.
        if let downloads = node("Downloads") {
            let installers = downloads.children.filter {
                !$0.isDir && ["dmg", "pkg", "iso"].contains(($0.name as NSString).pathExtension.lowercased())
            }
            let size = installers.reduce(Int64(0)) { $0 + $1.size }
            if size > 0 {
                out.append(CleanItem(
                    id: "installers", title: "Instaladores en Descargas (\(installers.count))",
                    detail: "Archivos .dmg, .pkg e .iso. Si la app ya está instalada, no hacen falta.",
                    paths: installers.map(\.path), size: size, tier: .review, contentsOnly: false,
                    disposal: .trash, runningApp: nil))
            }
        }

        // Dependencias de proyectos de programación.
        let modules = Analysis.folders(named: "node_modules", in: homeNode, minimum: 50 * 1024 * 1024)
            .filter { !$0.path.contains("/Library/") && !$0.path.contains("/.") }
        let modulesSize = modules.reduce(Int64(0)) { $0 + $1.size }
        if modulesSize > 0 {
            out.append(CleanItem(
                id: "node_modules", title: "Dependencias de proyectos (\(modules.count) carpetas node_modules)",
                detail: "Se recuperan con «npm install» en cada proyecto. Conviene borrarlas en los que ya no se tocan.",
                paths: modules.map(\.path), size: modulesSize, tier: .review, contentsOnly: false,
                disposal: .delete, runningApp: nil))
        }

        return out.sorted { $0.size > $1.size }
    }

    private static func prettify(_ raw: String) -> String {
        let parts = raw.split(separator: ".")
        guard parts.count >= 3, ["com", "org", "net", "io", "ai", "app", "dev", "us", "co"].contains(parts[0].lowercased()) else { return raw }
        return parts.dropFirst(2).joined(separator: " ").replacingOccurrences(of: "-", with: " ").capitalized
    }
}
