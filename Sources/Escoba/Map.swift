import EscobaCore
import SwiftUI

/// Reparte un rectángulo en celdas proporcionales, lo más cuadradas posible.
func treemap(_ sizes: [Double], in rect: CGRect) -> [CGRect] {
    var result = [CGRect](repeating: .zero, count: sizes.count)
    let total = sizes.reduce(0, +)
    guard total > 0, rect.width > 1, rect.height > 1 else { return result }
    let scale = Double(rect.width * rect.height) / total
    let areas = sizes.map { $0 * scale }
    var free = rect
    var index = 0

    while index < areas.count {
        let short = Double(min(free.width, free.height))
        func worst(_ row: [Double]) -> Double {
            let sum = row.reduce(0, +)
            guard let biggest = row.max(), let smallest = row.min(), smallest > 0, sum > 0 else { return .infinity }
            return max(short * short * biggest / (sum * sum), sum * sum / (short * short * smallest))
        }
        var row = [areas[index]]
        var next = index + 1
        while next < areas.count, worst(row + [areas[next]]) <= worst(row) {
            row.append(areas[next])
            next += 1
        }
        let sum = row.reduce(0, +)
        if free.width >= free.height {
            let width = CGFloat(sum / Double(free.height))
            var y = free.minY
            for (offset, area) in row.enumerated() {
                let height = width > 0 ? CGFloat(area) / width : 0
                result[index + offset] = CGRect(x: free.minX, y: y, width: width, height: height)
                y += height
            }
            free = CGRect(x: free.minX + width, y: free.minY, width: max(0, free.width - width), height: free.height)
        } else {
            let height = CGFloat(sum / Double(free.width))
            var x = free.minX
            for (offset, area) in row.enumerated() {
                let width = height > 0 ? CGFloat(area) / height : 0
                result[index + offset] = CGRect(x: x, y: free.minY, width: width, height: height)
                x += width
            }
            free = CGRect(x: free.minX, y: free.minY + height, width: free.width, height: max(0, free.height - height))
        }
        index = next
    }
    return result
}

struct MapView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let root = model.root, let current = model.mapNode {
            let _ = model.rev
            VStack(spacing: 0) {
                ScreenHeader(title: current === root ? "Mapa del disco" : current.name,
                             subtitle: "\(Fmt.bytes(current.size)) en \(current.files.formatted()) archivos. Clic en un bloque para entrar.")
                Breadcrumb(root: root, current: current).padding(.horizontal, 24).padding(.bottom, 12)
                TreemapView(node: current).frame(height: 250).padding(.horizontal, 24).padding(.bottom, 14)
                Divider()
                List {
                    ForEach(current.children) { child in
                        NodeRow(node: child, value: child.size, maxValue: current.children.first?.size ?? 1,
                                showFolder: false, onOpen: { model.mapNode = child })
                    }
                    if current.looseSize > 0 {
                        HStack {
                            Text("Archivos chicos sueltos").foregroundStyle(.secondary)
                            Spacer()
                            Text(Fmt.bytes(current.looseSize)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 3)
                        .padding(.leading, 28)
                    }
                }
                .listStyle(.inset)
            }
        } else {
            NeedsScan(symbol: "rectangle.3.group", message: "Acá se ve el disco como un mapa: cada bloque es una carpeta y su tamaño es lo que pesa.")
        }
    }
}

struct Breadcrumb: View {
    @Environment(AppModel.self) private var model
    let root: Node
    let current: Node

    var body: some View {
        let chain = ancestors
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(Array(chain.enumerated()), id: \.element.id) { index, node in
                    if index > 0 { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary) }
                    Button(node === root ? Fmt.tilde(root.path) : node.name) { model.mapNode = node }
                        .buttonStyle(.plain)
                        .foregroundStyle(node === current ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.accent))
                        .fontWeight(node === current ? .semibold : .regular)
                        .disabled(node === current)
                }
            }
            .font(.callout)
        }
    }

    private var ancestors: [Node] {
        var chain: [Node] = []
        var cursor: Node? = current
        while let node = cursor { chain.insert(node, at: 0); cursor = node.parent }
        return chain
    }
}

struct TreemapView: View {
    @Environment(AppModel.self) private var model
    let node: Node
    @StateObject private var hovered = Box<ObjectIdentifier?>(nil)

    var body: some View {
        let shown = Array(node.children.prefix(36))
        let rest = node.size - shown.reduce(Int64(0)) { $0 + $1.size }
        GeometryReader { geo in
            let sizes = shown.map { Double($0.size) } + (rest > 0 ? [Double(rest)] : [])
            let rects = treemap(sizes, in: CGRect(origin: .zero, size: geo.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, child in
                    cell(child, rect: rects[index], rank: index)
                }
                if rest > 0, let last = rects.last {
                    label("Resto", Fmt.bytes(rest), rect: last)
                        .background(Color.primary.opacity(0.06))
                        .frame(width: max(0, last.width - 2), height: max(0, last.height - 2))
                        .offset(x: last.minX + 1, y: last.minY + 1)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .animation(.easeOut(duration: 0.2), value: node.id)
    }

    @ViewBuilder
    private func cell(_ child: Node, rect: CGRect, rank: Int) -> some View {
        let picked = model.contains(child.path)
        // Los bloques más pesados llevan el color lleno; los demás se van aclarando.
        let strength = max(0.22, 1.0 - Double(rank) * 0.075)
        Button {
            if child.canDrill { model.mapNode = child }
        } label: {
            label(child.name, Fmt.bytes(child.size), rect: rect)
                .frame(width: max(0, rect.width - 2), height: max(0, rect.height - 2))
                .background(Theme.straw.opacity(hovered.value == child.id ? min(1, strength + 0.15) : strength))
                .overlay { if picked { Rectangle().strokeBorder(Theme.ink, lineWidth: 2) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: rect.minX + 1, y: rect.minY + 1)
        .onHover { hovered.value = $0 ? child.id : (hovered.value == child.id ? nil : hovered.value) }
        .help("\(child.name): \(Fmt.bytes(child.size))")
        .contextMenu {
            Button(picked ? "Destildar" : "Tildar para eliminar") { model.toggle(child) }
            Button("Mostrar en el Finder") { revealInFinder(child.path) }
        }
        .accessibilityLabel("\(child.name), \(Fmt.bytes(child.size))")
    }

    @ViewBuilder
    private func label(_ name: String, _ size: String, rect: CGRect) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            if rect.width > 64, rect.height > 24 {
                Text(name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
            }
            if rect.width > 64, rect.height > 44 {
                Text(size).font(.caption).monospacedDigit().opacity(0.75)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
