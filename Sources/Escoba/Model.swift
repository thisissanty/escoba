import AppKit
import EscobaCore
import Observation
import SwiftUI

enum Pane: String, CaseIterable, Identifiable {
    case overview, clean, growth, map, big, dups, apps
    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Resumen"
        case .clean: "Limpieza segura"
        case .growth: "Qué creció"
        case .map: "Mapa del disco"
        case .big: "Archivos grandes"
        case .dups: "Duplicados"
        case .apps: "Aplicaciones"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "internaldrive"
        case .clean: "checkmark.shield"
        case .growth: "chart.line.uptrend.xyaxis"
        case .map: "rectangle.3.group"
        case .big: "doc"
        case .dups: "doc.on.doc"
        case .apps: "square.grid.2x2"
        }
    }
}

enum Scope: Hashable {
    case home, disk, custom(String)

    var path: String {
        switch self {
        case .home: NSHomeDirectory()
        case .disk: "/System/Volumes/Data"
        case .custom(let path): path
        }
    }
}

@MainActor
@Observable
final class AppModel {
    enum Phase { case idle, scanning, ready }
    enum DupPhase { case idle, running, done }

    var phase: Phase = .idle
    var progressFiles = 0
    var progressBytes: Int64 = 0
    var progressPath = ""
    var scanSeconds = 0.0

    var root: Node?
    /// Sube cada vez que cambia el árbol, para que las vistas se redibujen.
    var rev = 0
    var scope: Scope = .home
    var denied: [String] = []

    var basket: [BasketItem] = []
    var cleanItems: [CleanItem] = []
    var hot: [[Node]] = [[], [], []]
    var big: [Node] = []
    var apps: [AppInfo] = []
    var appsLoading = false
    var dups: [DupGroup] = []
    var dupPhase: DupPhase = .idle
    var dupDone = 0
    var dupTotal = 0

    var pane: Pane? = .overview
    var mapNode: Node?
    var window = 1
    var showBasket = false
    var cleaning = false
    var cleaningLabel = ""
    var outcome: CleanOutcome?
    var total: Int64 = 0
    var free: Int64 = 0
    /// Acceso total al disco: con él, macOS no pregunta carpeta por carpeta.
    var fullAccess = false

    private var cancel = CancelFlag()
    private var dupCancel = CancelFlag()

    init() {
        refreshDisk()
        refreshAccess()
        // Al volver de Configuración del Sistema se vuelve a mirar el permiso.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in sharedModel.refreshAccess() }
        }
    }

    func refreshAccess() { fullAccess = Permissions.hasFullDiskAccess() }

    func refreshDisk() {
        let capacity = Disk.capacity()
        total = capacity.total
        free = capacity.free
    }

    // MARK: Escaneo

    func startScan() {
        guard phase != .scanning else { return }
        phase = .scanning
        progressFiles = 0; progressBytes = 0; progressPath = ""
        basket = []; outcome = nil; dups = []; dupPhase = .idle
        let path = scope.path
        let flag = CancelFlag()
        cancel = flag
        let started = Date()

        Task.detached(priority: .userInitiated) {
            let scanner = DiskScanner()
            scanner.cancel = flag
            var last = Date.distantPast
            scanner.onProgress = { files, bytes, current in
                let now = Date()
                guard now.timeIntervalSince(last) > 0.1 else { return }
                last = now
                Task { @MainActor in
                    self.progressFiles = files
                    self.progressBytes = bytes
                    self.progressPath = current
                }
            }
            let root = scanner.scan(path)
            let denied = scanner.deniedPaths
            await MainActor.run {
                guard !flag.isCancelled else { self.phase = .idle; return }
                self.root = root
                self.mapNode = root
                self.denied = denied
                self.scanSeconds = Date().timeIntervalSince(started)
                self.refreshDerived()
                self.phase = .ready
            }
        }
    }

    func cancelScan() {
        cancel.cancel()
        phase = root == nil ? .idle : .ready
    }

    func refreshDerived() {
        guard let root else { return }
        hot = (0..<3).map { Analysis.hotspots(root: root, window: $0) }
        big = Analysis.bigFiles(root: root)
        cleanItems = CleanCatalog.items(root: root, home: NSHomeDirectory())
        refreshDisk()
        rev += 1
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Analizar"
        panel.message = "Carpeta que se va a analizar"
        if panel.runModal() == .OK, let url = panel.url {
            scope = .custom(url.path)
            startScan()
        }
    }

    // MARK: Lista para eliminar

    var basketSize: Int64 { basket.reduce(0) { $0 + $1.size } }
    var safeItems: [CleanItem] { cleanItems.filter { $0.tier == .safe } }
    var reviewItems: [CleanItem] { cleanItems.filter { $0.tier == .review } }
    var safeSize: Int64 { safeItems.reduce(0) { $0 + $1.size } }

    func contains(_ id: String) -> Bool { basket.contains { $0.id == id } }

    /// Verdadero si la ruta ya entra dentro de algo tildado más arriba.
    func covered(_ path: String) -> Bool {
        basket.contains { item in item.id != path && item.paths.contains { path.hasPrefix($0 + "/") } }
    }

    private func add(_ item: BasketItem) {
        // Lo que queda adentro de lo nuevo sale de la lista para no contarlo dos veces.
        basket.removeAll { old in
            old.paths.allSatisfy { p in item.paths.contains { p == $0 || p.hasPrefix($0 + "/") } }
        }
        basket.append(item)
    }

    func toggle(_ item: CleanItem) {
        if contains(item.id) { basket.removeAll { $0.id == item.id }; return }
        add(BasketItem(id: item.id, title: item.title, detail: item.detail, paths: item.paths, size: item.size,
                       contentsOnly: item.contentsOnly, disposal: item.disposal))
    }

    func toggle(_ node: Node) {
        let path = node.path
        if contains(path) { basket.removeAll { $0.id == path }; return }
        guard node.parent != nil, !covered(path) else { return }
        add(BasketItem(id: path, title: node.name, detail: Fmt.tilde((path as NSString).deletingLastPathComponent),
                       paths: [path], size: node.size, contentsOnly: false, disposal: .trash))
    }

    func toggle(path: String, size: Int64) {
        if contains(path) { basket.removeAll { $0.id == path }; return }
        add(BasketItem(id: path, title: (path as NSString).lastPathComponent,
                       detail: Fmt.tilde((path as NSString).deletingLastPathComponent),
                       paths: [path], size: size, contentsOnly: false, disposal: .trash))
    }

    func toggle(_ app: AppInfo) {
        let id = "app:" + app.path
        if contains(id) { basket.removeAll { $0.id == id }; return }
        let extras = app.leftovers.isEmpty ? "" : " y \(app.leftovers.count) carpetas de datos"
        add(BasketItem(id: id, title: app.name, detail: "La aplicación\(extras)", paths: [app.path] + app.leftovers,
                       size: app.total, contentsOnly: false, disposal: .trash))
    }

    func selectAllSafe() {
        for item in safeItems where !contains(item.id) { toggle(item) }
    }

    func runClean() {
        let items = basket
        cleaning = true
        cleaningLabel = ""
        Task.detached(priority: .userInitiated) {
            let result = Cleaner.perform(items) { label in
                Task { @MainActor in self.cleaningLabel = label }
            }
            await MainActor.run { self.apply(result) }
        }
    }

    func emptyTrash() {
        let item = BasketItem(id: "trash", title: "Papelera", detail: "", paths: [NSHomeDirectory() + "/.Trash"],
                              size: outcome?.trashed ?? 0, contentsOnly: true, disposal: .emptyTrash)
        cleaning = true
        cleaningLabel = "Papelera"
        Task.detached {
            let result = Cleaner.perform([item]) { _ in }
            await MainActor.run {
                self.cleaning = false
                var merged = self.outcome ?? CleanOutcome()
                if result.trashEmptied {
                    merged.deleted += merged.trashed
                    merged.trashed = 0
                    merged.trashEmptied = true
                }
                merged.errors += result.errors
                self.outcome = merged
                self.root?.find(path: NSHomeDirectory() + "/.Trash")?.clearContents()
                self.refreshDerived()
            }
        }
    }

    private func apply(_ result: CleanOutcome) {
        if let root {
            for path in result.donePaths { root.find(path: path)?.detach() }
            for path in result.clearedPaths { root.find(path: path)?.clearContents() }
            // Si la carpeta abierta en el mapa ya no existe, volver a la raíz.
            var cursor = mapNode
            while let node = cursor, node !== root { cursor = node.parent }
            if cursor == nil { mapNode = root }
        }
        apps.removeAll { result.donePaths.contains($0.path) }
        dups = dups.compactMap { group in
            let left = group.paths.filter { !result.donePaths.contains($0) }
            return left.count > 1 ? DupGroup(id: group.id, size: group.size, paths: left) : nil
        }
        basket = []
        outcome = result
        cleaning = false
        refreshDerived()
    }

    // MARK: Duplicados y aplicaciones

    func findDuplicates() {
        guard let root, dupPhase != .running else { return }
        dupPhase = .running
        dupDone = 0; dupTotal = 0
        let files = Analysis.allFiles(root: root).map { (path: $0.path, size: $0.size) }
        let flag = CancelFlag()
        dupCancel = flag
        Task.detached(priority: .utility) {
            var last = Date.distantPast
            let groups = Duplicates.find(files: files, cancel: flag) { done, total in
                let now = Date()
                guard now.timeIntervalSince(last) > 0.15 || done == total else { return }
                last = now
                Task { @MainActor in self.dupDone = done; self.dupTotal = total }
            }
            await MainActor.run {
                guard !flag.isCancelled else { self.dupPhase = .idle; return }
                self.dups = groups
                self.dupPhase = .done
            }
        }
    }

    func cancelDuplicates() {
        dupCancel.cancel()
        dupPhase = .idle
    }

    func loadApps() {
        guard apps.isEmpty, !appsLoading else { return }
        appsLoading = true
        let flag = CancelFlag()
        Task.detached(priority: .utility) {
            let list = AppCatalog.list(cancel: flag)
            await MainActor.run {
                self.apps = list
                self.appsLoading = false
            }
        }
    }

    func openFullDiskAccess() {
        refreshAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    func openInMap(_ node: Node) {
        var target: Node? = node
        while let current = target, !current.canDrill { target = current.parent }
        mapNode = target ?? root
        pane = .map
    }
}
