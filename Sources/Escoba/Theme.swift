import AppKit
import EscobaCore
import SwiftUI

enum Theme {
    /// Paja: el único color de marca. Se usa en acciones, selección y barras.
    static let straw = Color(red: 0.93, green: 0.72, blue: 0.30)
    static let strawDeep = Color(red: 0.85, green: 0.62, blue: 0.18)
    static let ink = Color(red: 0.16, green: 0.11, blue: 0.02)
    /// Crecimiento reciente.
    static let growth = Color(red: 0.84, green: 0.38, blue: 0.27)
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.95, green: 0.76, blue: 0.36, alpha: 1)
            : NSColor(srgbRed: 0.53, green: 0.34, blue: 0.0, alpha: 1)
    })
}

/// Guarda un valor local de una vista. Reemplaza a @State, que en este SDK
/// necesita un complemento del compilador que solo trae Xcode completo.
final class Box<Value>: ObservableObject {
    @Published var value: Value
    init(_ value: Value) { self.value = value }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration)
    }
}

private struct PrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var enabled
    @StateObject private var hovering = Box(false)

    var body: some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            .background(hovering.value || configuration.isPressed ? Theme.strawDeep : Theme.straw, in: RoundedRectangle(cornerRadius: 8))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(enabled ? 1 : 0.45)
            .onHover { hovering.value = $0 }
            .animation(.easeOut(duration: 0.15), value: hovering.value)
    }
}

/// Barra proporcional para comparar pesos en una lista.
struct SizeBar: View {
    let fraction: Double
    var color: Color = Theme.straw

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(color).frame(width: max(3, geo.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

struct FileIcon: View {
    let path: String
    var size: CGFloat = 20

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Encabezado común de cada pantalla: título, una línea de contexto y controles a la derecha.
struct ScreenHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title2.weight(.semibold))
                Text(subtitle).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// Estado vacío que explica qué va a aparecer en la pantalla.
struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 34, weight: .light)).foregroundStyle(.tertiary)
            Text(title).font(.headline)
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }
}

func revealInFinder(_ path: String) {
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
}

func copyToClipboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}
