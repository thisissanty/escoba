import EscobaCore
import SwiftUI

@MainActor let sharedModel = AppModel()

struct EscobaApp: App {
    private var model: AppModel { sharedModel }

    var body: some Scene {
        Window("Escoba", id: "main") {
            ContentView()
                .environment(model)
                .tint(Theme.accent)
                .frame(minWidth: 900, minHeight: 600)
        }
        .defaultSize(width: 1080, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .toolbar) {
                Button("Analizar de nuevo") { model.startScan() }
                    .keyboardShortcut("r")
                    .disabled(model.phase == .scanning)
            }
        }
    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            // El pie va fuera de la lista: adentro, la lista quedaba desplazable y corrida.
            VStack(spacing: 0) {
                List(selection: $model.pane) {
                    ForEach(Pane.allCases) { pane in
                        Label(pane.title, systemImage: pane.symbol)
                            .badge(badge(for: pane))
                            .tag(pane)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                PlumeroLink()
                DiskFooter()
            }
            .navigationSplitViewColumnWidth(min: 230, ideal: 250, max: 300)
        } detail: {
            Group {
                switch model.pane ?? .overview {
                case .overview: OverviewView()
                case .clean: CleanView()
                case .growth: GrowthView()
                case .map: MapView()
                case .big: BigFilesView()
                case .dups: DuplicatesView()
                case .apps: AppsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .textBackgroundColor))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !model.basket.isEmpty { BasketBar().transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .animation(.easeOut(duration: 0.2), value: model.basket.isEmpty)
        }
        .sheet(isPresented: $model.showBasket) { BasketSheet().environment(model) }
    }

    private func badge(for pane: Pane) -> Text? {
        guard model.phase == .ready else { return nil }
        switch pane {
        case .clean: return model.safeSize > 0 ? Text(Fmt.bytes(model.safeSize)) : nil
        case .growth: return model.root.map { Text(Fmt.bytes($0.recent(1))) }
        case .big: return model.big.isEmpty ? nil : Text("\(model.big.count)")
        default: return nil
        }
    }
}

/// Enlace a Plumero, la app hermana: Escoba mira el disco, Plumero la memoria.
/// Si no está instalada, lleva a la página de donde se baja.
struct PlumeroLink: View {
    private static let bundleID = "app.plumero.mac"
    private static let download = URL(string: "https://github.com/thisissanty/plumero/releases/latest")!

    var body: some View {
        let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID)
        Button {
            if let app { NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) }
            else { NSWorkspace.shared.open(Self.download) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "memorychip").foregroundStyle(.secondary).frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app != nil ? "Abrir Plumero" : "Conseguir Plumero")
                    Text("Si la Mac anda lenta: memoria y procesos").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Divider() }
        .help(app != nil ? "Abre Plumero, la app hermana de Escoba" : "Abre la página de descarga de Plumero")
    }
}

/// Pie de la barra lateral: cuánto queda libre, siempre a la vista.
struct DiskFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SizeBar(fraction: model.total > 0 ? Double(model.total - model.free) / Double(model.total) : 0, color: .secondary)
            Text("\(Fmt.bytes(model.free)) libres de \(Fmt.bytes(model.total))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

struct BasketBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(Fmt.bytes(model.basketSize)) para liberar").font(.headline).monospacedDigit()
                Text(model.basket.count == 1 ? "1 elemento tildado" : "\(model.basket.count) elementos tildados")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Destildar todo") { model.basket = [] }
            Button("Revisar y eliminar…") { model.showBasket = true }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}
