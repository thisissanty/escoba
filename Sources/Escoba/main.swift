import EscobaCore
import Foundation

// Modo de línea de comandos para verificar el motor: Escoba --scan <carpeta>
if let index = CommandLine.arguments.firstIndex(of: "--scan") {
    let path = CommandLine.arguments.count > index + 1 ? CommandLine.arguments[index + 1] : NSHomeDirectory()
    let started = Date()
    let scanner = DiskScanner()
    let root = scanner.scan(path)
    print("raíz: \(root.path)")
    print("total: \(root.size) bytes (\(Fmt.bytes(root.size))), \(root.files) archivos, \(String(format: "%.1f", Date().timeIntervalSince(started))) s")
    print("sin permiso: \(scanner.deniedPaths.count)")
    for child in root.children.prefix(12) { print("  \(child.size)\t\(child.name)") }
    for window in 0..<3 {
        print("creció en \(Node.windows[window]) días: \(Fmt.bytes(root.recent(window)))")
        for node in Analysis.hotspots(root: root, window: window).prefix(8) {
            print("  \(Fmt.bytes(node.recent(window)))\t\(Fmt.tilde(node.path))")
        }
    }
    print("limpieza:")
    for item in CleanCatalog.items(root: root, home: NSHomeDirectory()) {
        print("  \(item.tier == .safe ? "segura" : "revisar")\t\(Fmt.bytes(item.size))\t\(item.title)\(item.runningApp.map { " [abierta: \($0)]" } ?? "")")
    }
    exit(0)
}

// Prueba interna del borrado sobre una carpeta descartable: Escoba --probar-borrado <carpeta>
if let index = CommandLine.arguments.firstIndex(of: "--probar-borrado"), CommandLine.arguments.count > index + 1 {
    let base = CommandLine.arguments[index + 1]
    let items = [
        BasketItem(id: "a", title: "directo", detail: "", paths: [base + "/directo"], size: 0, contentsOnly: false, disposal: .delete),
        BasketItem(id: "b", title: "contenido", detail: "", paths: [base + "/contenido"], size: 0, contentsOnly: true, disposal: .delete),
        BasketItem(id: "c", title: "papelera", detail: "", paths: [base + "/papelera.bin"], size: 0, contentsOnly: false, disposal: .trash),
        BasketItem(id: "d", title: "protegida", detail: "", paths: [NSHomeDirectory() + "/Documents"], size: 0, contentsOnly: false, disposal: .delete),
        BasketItem(id: "e", title: "fuera", detail: "", paths: ["/private/etc/hosts"], size: 0, contentsOnly: false, disposal: .delete),
    ]
    let out = Cleaner.perform(items) { _ in }
    print("borrado: \(out.deleted) bytes, papelera: \(out.trashed) bytes")
    print("hechos: \(out.donePaths.count), vaciados: \(out.clearedPaths.count)")
    for e in out.errors { print("error: \(e)") }
    exit(0)
}

EscobaApp.main()
