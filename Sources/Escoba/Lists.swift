import EscobaCore
import SwiftUI

/// Fila de carpeta o archivo, compartida por las pantallas que listan el árbol.
struct NodeRow: View {
    @Environment(AppModel.self) private var model
    let node: Node
    let value: Int64
    let maxValue: Int64
    var color: Color = Theme.straw
    var showFolder = true
    var onOpen: (() -> Void)?

    var body: some View {
        let path = node.path
        let covered = model.covered(path)
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { covered || model.contains(path) }, set: { _ in model.toggle(node) }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(covered || node.denied || node.parent == nil)
                .help(covered ? "Ya está incluido en una carpeta tildada" : "Tildar para eliminar")
            FileIcon(path: path)
            VStack(alignment: .leading, spacing: 1) {
                Text(node.name).lineLimit(1).truncationMode(.middle)
                if node.denied {
                    Text("Sin permiso de lectura").font(.caption).foregroundStyle(.secondary)
                } else if showFolder {
                    Text(Fmt.tilde((path as NSString).deletingLastPathComponent))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                }
            }
            Spacer(minLength: 10)
            SizeBar(fraction: maxValue > 0 ? Double(value) / Double(maxValue) : 0, color: color).frame(width: 110)
            Text(Fmt.bytes(value)).monospacedDigit().frame(width: 84, alignment: .trailing)
            if let onOpen {
                Button(action: onOpen) { Image(systemName: "chevron.right").font(.caption.weight(.semibold)) }
                    .buttonStyle(.borderless)
                    .opacity(node.canDrill ? 1 : 0)
                    .disabled(!node.canDrill)
                    .accessibilityLabel("Abrir \(node.name)")
            }
        }
        .padding(.vertical, 3)
        .contextMenu {
            Button("Mostrar en el Finder") { revealInFinder(path) }
            Button("Ver en el mapa") { model.openInMap(node) }
            Button("Copiar ruta") { copyToClipboard(path) }
        }
    }
}

struct NeedsScan: View {
    @Environment(AppModel.self) private var model
    let symbol: String
    let message: String

    var body: some View {
        VStack(spacing: 14) {
            if model.phase == .scanning {
                ProgressView()
                Text("Analizando… \(model.progressFiles.formatted()) archivos").foregroundStyle(.secondary).monospacedDigit()
            } else {
                EmptyState(symbol: symbol, title: "Falta analizar el disco", message: message).frame(maxHeight: 190)
                Button("Analizar") { model.startScan() }.buttonStyle(PrimaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: Limpieza segura

struct CleanView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.root == nil {
            NeedsScan(symbol: "checkmark.shield", message: "Acá aparecen los cachés y temporales que se regeneran solos, cada uno con su explicación.")
        } else {
            VStack(spacing: 0) {
                ScreenHeader(title: "Limpieza segura", subtitle: "Lo de arriba se regenera solo. Lo de abajo conviene mirarlo antes de tildar.") {
                    Button("Tildar todo lo seguro") { model.selectAllSafe() }
                        .disabled(model.safeItems.allSatisfy { model.contains($0.id) })
                }
                Divider()
                List {
                    if !model.safeItems.isEmpty {
                        Section("Se regenera solo · \(Fmt.bytes(model.safeSize))") {
                            ForEach(model.safeItems) { CleanRow(item: $0) }
                        }
                    }
                    if !model.reviewItems.isEmpty {
                        Section("Conviene revisar") {
                            ForEach(model.reviewItems) { CleanRow(item: $0) }
                        }
                    }
                    if model.cleanItems.isEmpty {
                        Text("No hay nada para limpiar: los cachés pesan menos de 20 MB.").foregroundStyle(.secondary)
                    }
                }
                .listStyle(.inset)
            }
        }
    }
}

struct CleanRow: View {
    @Environment(AppModel.self) private var model
    let item: CleanItem

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Toggle("", isOn: Binding(get: { model.contains(item.id) }, set: { _ in model.toggle(item) }))
                .toggleStyle(.checkbox)
                .labelsHidden()
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                Text(item.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let app = item.runningApp {
                    Label("\(app) está abierta. Conviene cerrarla antes.", systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 12)
            Text(item.size > 0 ? Fmt.bytes(item.size) : "—").monospacedDigit()
        }
        .padding(.vertical, 5)
        .contextMenu {
            if let first = item.paths.first {
                Button("Mostrar en el Finder") { revealInFinder(first) }
                Button("Copiar ruta") { copyToClipboard(item.paths.joined(separator: "\n")) }
            }
        }
    }
}

// MARK: Qué creció

struct GrowthView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        if let root = model.root {
            let _ = model.rev
            let window = model.window
            let spots = model.hot[window]
            VStack(spacing: 0) {
                ScreenHeader(
                    title: "\(Fmt.bytes(root.recent(window))) en \(Node.windows[window]) días",
                    subtitle: "Archivos creados o modificados en ese plazo, agrupados en la carpeta que mejor explica cada salto."
                ) {
                    Picker("Plazo", selection: $model.window) {
                        ForEach(0..<3, id: \.self) { Text("\(Node.windows[$0]) días").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                Divider()
                if spots.isEmpty {
                    EmptyState(symbol: "chart.line.uptrend.xyaxis", title: "Nada creció en este plazo", message: "No hay archivos nuevos o modificados que pesen lo suficiente para aparecer acá.")
                } else {
                    List(spots) { node in
                        NodeRow(node: node, value: node.recent(window), maxValue: spots.first?.recent(window) ?? 1,
                                color: Theme.growth, onOpen: { model.openInMap(node) })
                    }
                    .listStyle(.inset)
                }
            }
        } else {
            NeedsScan(symbol: "chart.line.uptrend.xyaxis", message: "Acá se ve qué llenó el disco en los últimos 7, 30 o 90 días, carpeta por carpeta.")
        }
    }
}

// MARK: Archivos grandes

struct BigFilesView: View {
    @Environment(AppModel.self) private var model
    @StateObject private var search = Box("")
    @StateObject private var minimum = Box(Int64(100))
    @StateObject private var byDate = Box(false)

    var body: some View {
        if model.root == nil {
            NeedsScan(symbol: "doc", message: "Acá se listan los archivos de más de 100 MB, del más pesado al más liviano.")
        } else {
            let _ = model.rev
            let files = filtered
            VStack(spacing: 0) {
                ScreenHeader(title: "Archivos grandes", subtitle: "\(files.count) archivos, \(Fmt.bytes(files.reduce(0) { $0 + $1.size })) en total.") {
                    HStack(spacing: 10) {
                        Picker("Tamaño mínimo", selection: $minimum.value) {
                            Text("Más de 100 MB").tag(Int64(100))
                            Text("Más de 500 MB").tag(Int64(500))
                            Text("Más de 1 GB").tag(Int64(1000))
                        }
                        .labelsHidden().fixedSize()
                        Picker("Orden", selection: $byDate.value) {
                            Text("Por tamaño").tag(false)
                            Text("Más viejos primero").tag(true)
                        }
                        .labelsHidden().fixedSize()
                    }
                }
                Divider()
                if files.isEmpty {
                    EmptyState(symbol: "doc", title: "Sin resultados", message: "Ningún archivo coincide con el filtro.")
                } else {
                    List(files) { node in
                        HStack(spacing: 0) {
                            NodeRow(node: node, value: node.size, maxValue: model.big.first?.size ?? 1)
                            Text(Fmt.ago(node.mtime)).font(.callout).foregroundStyle(.secondary).frame(width: 110, alignment: .trailing)
                        }
                    }
                    .listStyle(.inset)
                }
            }
            .searchable(text: $search.value, placement: .toolbar, prompt: "Buscar por nombre")
        }
    }

    private var filtered: [Node] {
        var list = model.big.filter { $0.size >= minimum.value * 1_000_000 }
        if !search.value.isEmpty { list = list.filter { $0.name.localizedCaseInsensitiveContains(search.value) } }
        if byDate.value { list.sort { $0.mtime < $1.mtime } }
        return list
    }
}

// MARK: Duplicados

struct DuplicatesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.root == nil {
            NeedsScan(symbol: "doc.on.doc", message: "Acá se buscan copias idénticas entre los archivos de 20 MB o más.")
        } else {
            VStack(spacing: 0) {
                ScreenHeader(title: "Duplicados", subtitle: subtitle) {
                    switch model.dupPhase {
                    case .running: Button("Cancelar") { model.cancelDuplicates() }
                    case .idle: Button("Buscar duplicados") { model.findDuplicates() }.buttonStyle(PrimaryButtonStyle())
                    case .done: Button("Buscar de nuevo") { model.findDuplicates() }
                    }
                }
                Divider()
                switch model.dupPhase {
                case .idle:
                    EmptyState(symbol: "doc.on.doc", title: "Copias idénticas", message: "Se comparan por contenido completo, no por nombre. Puede tardar unos minutos si hay muchos videos.")
                case .running:
                    VStack(spacing: 12) {
                        ProgressView(value: model.dupTotal > 0 ? Double(model.dupDone) / Double(model.dupTotal) : 0).frame(width: 260)
                        Text(model.dupTotal > 0 ? "Comparando \(model.dupDone) de \(model.dupTotal) archivos" : "Agrupando por tamaño…")
                            .foregroundStyle(.secondary).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .done:
                    if model.dups.isEmpty {
                        EmptyState(symbol: "checkmark.circle", title: "Sin duplicados", message: "No hay dos archivos grandes con el mismo contenido.")
                    } else {
                        List {
                            ForEach(model.dups) { group in
                                Section {
                                    ForEach(group.paths, id: \.self) { path in DupRow(path: path, size: group.size) }
                                } header: {
                                    HStack {
                                        Text("\(group.paths.count) copias de \(Fmt.bytes(group.size))")
                                        Spacer()
                                        Button("Dejar solo la primera") {
                                            for path in group.paths.dropFirst() where !model.contains(path) { model.toggle(path: path, size: group.size) }
                                        }
                                        .buttonStyle(.link)
                                        .font(.callout)
                                    }
                                }
                            }
                        }
                        .listStyle(.inset)
                    }
                }
            }
        }
    }

    private var subtitle: String {
        guard model.dupPhase == .done, !model.dups.isEmpty else { return "Copias idénticas entre los archivos de 20 MB o más." }
        return "\(model.dups.count) grupos. Dejando una copia de cada uno se liberan \(Fmt.bytes(model.dups.reduce(0) { $0 + $1.wasted }))."
    }
}

struct DupRow: View {
    @Environment(AppModel.self) private var model
    let path: String
    let size: Int64

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { model.contains(path) }, set: { _ in model.toggle(path: path, size: size) }))
                .toggleStyle(.checkbox).labelsHidden()
            FileIcon(path: path)
            VStack(alignment: .leading, spacing: 1) {
                Text((path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text(Fmt.tilde((path as NSString).deletingLastPathComponent)).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            Spacer()
        }
        .padding(.vertical, 3)
        .contextMenu {
            Button("Mostrar en el Finder") { revealInFinder(path) }
            Button("Copiar ruta") { copyToClipboard(path) }
        }
    }
}

// MARK: Aplicaciones

struct AppsView: View {
    @Environment(AppModel.self) private var model
    @StateObject private var byUse = Box(false)

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Aplicaciones", subtitle: "Al tildar una app también se van sus carpetas de datos. Todo va a la Papelera.") {
                Picker("Orden", selection: $byUse.value) {
                    Text("Más pesadas").tag(false)
                    Text("Sin usar hace más tiempo").tag(true)
                }
                .labelsHidden().fixedSize()
            }
            Divider()
            if model.appsLoading && model.apps.isEmpty {
                VStack(spacing: 12) { ProgressView(); Text("Midiendo aplicaciones…").foregroundStyle(.secondary) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let apps = sorted
                List(apps) { app in
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(get: { model.contains("app:" + app.path) }, set: { _ in model.toggle(app) }))
                            .toggleStyle(.checkbox).labelsHidden()
                        FileIcon(path: app.path, size: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(app.name)
                            Text(app.leftovers.isEmpty ? "Sin datos aparte" : "\(Fmt.bytes(app.leftoverSize)) de datos en \(app.leftovers.count) carpetas")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 10)
                        Text(app.lastUsed.map { "Usada \(Fmt.ago(Int($0.timeIntervalSince1970)))" } ?? "Sin registro de uso")
                            .font(.callout).foregroundStyle(.secondary).frame(width: 170, alignment: .trailing)
                        SizeBar(fraction: Double(app.total) / Double(max(1, model.apps.first?.total ?? 1))).frame(width: 90)
                        Text(Fmt.bytes(app.total)).monospacedDigit().frame(width: 84, alignment: .trailing)
                    }
                    .padding(.vertical, 3)
                    .contextMenu {
                        Button("Mostrar en el Finder") { revealInFinder(app.path) }
                        ForEach(app.leftovers, id: \.self) { path in
                            Button("Mostrar \(Fmt.tilde(path))") { revealInFinder(path) }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .onAppear { model.loadApps() }
    }

    private var sorted: [AppInfo] {
        guard byUse.value else { return model.apps }
        return model.apps.sorted { ($0.lastUsed ?? .distantPast) < ($1.lastUsed ?? .distantPast) }
    }
}
