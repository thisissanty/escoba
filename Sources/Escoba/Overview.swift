import EscobaCore
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(Fmt.bytes(model.free)) libres")
                        .font(.system(size: 40, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("de \(Fmt.bytes(model.total)) en este disco")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                DiskBar().padding(.top, 20)

                Group {
                    switch model.phase {
                    case .idle: idle
                    case .scanning: scanning
                    case .ready: findings
                    }
                }
                .padding(.top, 32)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 36)
            .frame(maxWidth: 760, alignment: .leading)
        }
    }

    private var idle: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Escoba mira qué ocupa el disco, qué lo llenó en las últimas semanas y qué se puede borrar sin riesgo. Analizar no cambia nada: solo se borra lo que se tilda y se confirma.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 560, alignment: .leading)
            if model.fullAccess {
                ScanControls()
                Label("Acceso total al disco concedido. macOS no va a preguntar carpeta por carpeta.", systemImage: "checkmark.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                AccessSetup()
            }
        }
    }

    private var scanning: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Analizando… \(model.progressFiles.formatted()) archivos, \(Fmt.bytes(model.progressBytes))")
                    .monospacedDigit()
            }
            Text(Fmt.tilde(model.progressPath))
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Button("Cancelar") { model.cancelScan() }.padding(.top, 6)
        }
    }

    private var findings: some View {
        let _ = model.rev
        return VStack(alignment: .leading, spacing: 0) {
            if let root = model.root {
                FindingRow(pane: .clean, title: "\(Fmt.bytes(model.safeSize)) se pueden liberar sin riesgo",
                           detail: "Cachés y temporales de \(model.safeItems.count) orígenes. Se regeneran solos.")
                FindingRow(pane: .growth, title: "\(Fmt.bytes(root.recent(1))) aparecieron en los últimos 30 días",
                           detail: model.hot[1].first.map { "Lo que más creció: \(Fmt.tilde($0.path))" } ?? "Sin cambios grandes.")
                FindingRow(pane: .map, title: "\(Fmt.bytes(root.size)) analizados en \(root.files.formatted()) archivos",
                           detail: root.children.first.map { "La carpeta más pesada es \($0.name), con \(Fmt.bytes($0.size))." } ?? "")
                FindingRow(pane: .big, title: "\(model.big.count) archivos de más de 100 MB",
                           detail: "Suman \(Fmt.bytes(model.big.reduce(0) { $0 + $1.size })).")
                FindingRow(pane: .dups, title: "Duplicados", detail: "Buscar copias idénticas entre los archivos grandes.")
                FindingRow(pane: .apps, title: "Aplicaciones", detail: "Cuánto pesa cada una y cuándo se usó por última vez.")
            }
            if !model.denied.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lock").foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("macOS no dejó leer \(model.denied.count) carpetas, así que no entran en la cuenta.")
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Dar acceso total al disco…") { model.openFullDiskAccess() }.buttonStyle(.link)
                        Text("Es un solo permiso y se da una vez. Después hay que cerrar y volver a abrir Escoba.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 20)
            }
            ScanControls(compact: true).padding(.top, 24)
        }
    }
}

/// Paso inicial: un solo permiso, una sola vez, en lugar de un aviso por carpeta.
struct AccessSetup: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Un solo permiso, una sola vez").font(.headline)
            Text("Con «Acceso total al disco», macOS deja de preguntar carpeta por carpeta y Escoba puede medir todo, incluida la Papelera.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                step(1, "Abrir la configuración con el botón de abajo.")
                step(2, "Activar Escoba en la lista. Si no aparece, sumarla con el botón +.")
                step(3, "Aceptar cuando macOS ofrezca cerrar y volver a abrir Escoba.")
            }
            HStack(spacing: 12) {
                Button("Abrir Configuración del Sistema…") { model.openFullDiskAccess() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                Button("Analizar sin ese permiso") { model.startScan() }
            }
            .padding(.top, 4)
            Text("Sin el permiso, macOS pregunta por cada carpeta y algunas quedan sin medir.")
                .font(.callout)
                .foregroundStyle(.tertiary)
        }
        .padding(18)
        .frame(maxWidth: 560, alignment: .leading)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number).").monospacedDigit().foregroundStyle(.secondary)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Barra del disco: ocupado, lo tildado para liberar y lo libre.
struct DiskBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let total = max(1, Double(model.total))
        let basket = Double(model.basketSize)
        let used = max(0, Double(model.total - model.free) - basket)
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    Rectangle().fill(.secondary).frame(width: geo.size.width * used / total)
                    if basket > 0 {
                        Rectangle().fill(Theme.straw).frame(width: max(3, geo.size.width * basket / total))
                    }
                    Rectangle().fill(.quaternary)
                }
                .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .frame(height: 14)
            HStack(spacing: 18) {
                legend(.secondary, "Ocupado")
                if basket > 0 { legend(Theme.straw, "Tildado: \(Fmt.bytes(model.basketSize))") }
                legend(Color(nsColor: .quaternaryLabelColor), "Libre")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .animation(.easeOut(duration: 0.25), value: model.basketSize)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Disco: \(Fmt.bytes(model.free)) libres de \(Fmt.bytes(model.total))")
    }

    private func legend(_ color: some ShapeStyle, _ text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            Text(text)
        }
    }
}

struct ScanControls: View {
    @Environment(AppModel.self) private var model
    var compact = false

    var body: some View {
        HStack(spacing: 12) {
            if compact {
                Button("Analizar de nuevo") { model.startScan() }
            } else {
                Button("Analizar") { model.startScan() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            Menu {
                Button("Carpeta personal") { model.scope = .home; model.startScan() }
                Button("Todo el disco") { model.scope = .disk; model.startScan() }
                Divider()
                Button("Otra carpeta…") { model.chooseFolder() }
            } label: {
                Text(scopeLabel)
            }
            .fixedSize()
        }
    }

    private var scopeLabel: String {
        switch model.scope {
        case .home: "Carpeta personal"
        case .disk: "Todo el disco"
        case .custom(let path): Fmt.tilde(path)
        }
    }
}

struct FindingRow: View {
    @Environment(AppModel.self) private var model
    let pane: Pane
    let title: String
    let detail: String
    @StateObject private var hovering = Box(false)

    var body: some View {
        Button {
            model.pane = pane
        } label: {
            HStack(spacing: 14) {
                Image(systemName: pane.symbol)
                    .font(.system(size: 17))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).monospacedDigit()
                    Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 10)
            .background(hovering.value ? Color.primary.opacity(0.05) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering.value = $0 }
        .overlay(alignment: .bottom) { Divider().padding(.leading, 50) }
    }
}
