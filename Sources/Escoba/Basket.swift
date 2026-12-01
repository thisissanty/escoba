import EscobaCore
import SwiftUI

/// Confirmación antes de borrar. Es el único paso que no se puede saltear.
struct BasketSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let outcome = model.outcome, model.basket.isEmpty {
                result(outcome)
            } else {
                review
            }
        }
        .frame(width: 580)
        .frame(minHeight: 320, maxHeight: 620)
        .interactiveDismissDisabled(model.cleaning)
    }

    private var review: some View {
        let direct = model.basket.filter { $0.disposal != .trash }
        let trash = model.basket.filter { $0.disposal == .trash }
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Liberar \(Fmt.bytes(model.basketSize))").font(.title2.weight(.semibold)).monospacedDigit()
                Text("Esto es todo lo tildado. Lo que no está en la lista no se toca.").foregroundStyle(.secondary)
            }
            .padding(24)
            Divider()
            List {
                if !direct.isEmpty {
                    Section("Se borra directo · no se puede deshacer") {
                        ForEach(direct) { row($0) }
                    }
                }
                if !trash.isEmpty {
                    Section("Va a la Papelera · se puede recuperar") {
                        ForEach(trash) { row($0) }
                    }
                }
            }
            .listStyle(.inset)
            Divider()
            HStack {
                if model.cleaning {
                    ProgressView().controlSize(.small)
                    Text(model.cleaningLabel).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction).disabled(model.cleaning)
                Button("Eliminar") { model.runClean() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.cleaning || model.basket.isEmpty)
            }
            .padding(16)
        }
    }

    private func row(_ item: BasketItem) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).lineLimit(1).truncationMode(.middle)
                Text(item.paths.count > 1 ? "\(item.paths.count) ubicaciones" : Fmt.tilde(item.paths.first ?? ""))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            Spacer()
            Text(Fmt.bytes(item.size)).monospacedDigit()
            Button {
                model.basket.removeAll { $0.id == item.id }
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .disabled(model.cleaning)
            .help("Sacar de la lista")
            .accessibilityLabel("Sacar \(item.title) de la lista")
        }
        .padding(.vertical, 2)
    }

    private func result(_ outcome: CleanOutcome) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(outcome.deleted > 0 ? "\(Fmt.bytes(outcome.deleted)) liberados" : "Listo")
                .font(.title2.weight(.semibold)).monospacedDigit()
            Text("Ahora quedan \(Fmt.bytes(model.free)) libres.").foregroundStyle(.secondary)
            if outcome.trashed > 0 {
                HStack(spacing: 12) {
                    Text("\(Fmt.bytes(outcome.trashed)) están en la Papelera. El espacio se libera recién al vaciarla.")
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if model.cleaning { ProgressView().controlSize(.small) }
                    Button("Vaciar la Papelera") { model.emptyTrash() }.disabled(model.cleaning)
                }
                .padding(12)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            }
            if !outcome.errors.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Quedó sin borrar").font(.headline)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(outcome.errors, id: \.self) { Text($0).font(.callout).foregroundStyle(.secondary) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 150)
                }
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Cerrar") { model.outcome = nil; dismiss() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
    }
}
