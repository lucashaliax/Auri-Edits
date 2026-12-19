import SwiftUI
import AuriCore

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            if model.history.isEmpty {
                EmptyStateView(symbol: "clock.arrow.circlepath", title: "Nenhuma propagação ainda",
                               message: "Cada vez que você roda o Propagar no Lightroom, o resumo aparece aqui: fotos, âncoras usadas, confiança e avisos.")
            } else {
                HStack(spacing: 0) {
                    List(selection: $model.selectedHistory) {
                        ForEach(model.history) { h in
                            HistoryRow(entry: h.entry).tag(h.id as String?)
                        }
                    }
                    .listStyle(.inset)
                    .frame(width: 300)
                    Divider()
                    if let h = model.history.first(where: { $0.id == model.selectedHistory }) {
                        HistoryDetail(entry: h.entry)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        EmptyStateView(symbol: "clock", title: "Escolha uma execução", message: "Selecione uma propagação na lista.")
                    }
                }
            }
        }
        .navigationTitle("Histórico")
        .navigationSubtitle(Fmt.plural(model.history.count, "propagação", "propagações"))
    }
}

struct HistoryRow: View {
    var entry: HistoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(Fmt.date(entry.parsedDate)).font(.body.weight(.medium))
                Spacer()
                if !entry.warnings.isEmpty || entry.errors > 0 {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warn).font(.caption)
                }
            }
            Text("\(Fmt.catalogName(entry.catalog)) · \(Fmt.plural(entry.stats.targets, "foto", "fotos"))")
                .font(.caption).foregroundStyle(.secondary)
            ConfidenceBar(stats: entry.stats).frame(height: 5)
        }
        .padding(.vertical, 4)
    }
}

struct ConfidenceBar: View {
    var stats: JobStats

    var body: some View {
        GeometryReader { geo in
            let total = max(1, stats.alta + stats.media + stats.baixa)
            HStack(spacing: 1) {
                Rectangle().fill(Theme.good).frame(width: geo.size.width * CGFloat(stats.alta) / CGFloat(total))
                Rectangle().fill(Theme.warn).frame(width: geo.size.width * CGFloat(stats.media) / CGFloat(total))
                Rectangle().fill(Theme.bad).frame(width: geo.size.width * CGFloat(stats.baixa) / CGFloat(total))
            }
            .clipShape(Capsule())
        }
    }
}

struct HistoryDetail: View {
    @Environment(AppModel.self) private var model
    var entry: HistoryEntry

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Fmt.date(entry.parsedDate)).font(.title.weight(.semibold))
                    Text("Catálogo \(Fmt.catalogName(entry.catalog))").font(.callout).foregroundStyle(.secondary)
                }

                HStack(spacing: 12) {
                    StatTile(value: Fmt.int(entry.stats.targets), label: "fotos propagadas", symbol: "photo.stack")
                    StatTile(value: "\(Fmt.int(entry.stats.anchorsUsed)) de \(Fmt.int(entry.stats.anchors))", label: "âncoras usadas", symbol: "pin.fill")
                    StatTile(value: Fmt.int(entry.stats.calibrated), label: "com calibração de câmera", symbol: "camera.filters")
                    StatTile(value: "\(Fmt.number(entry.stats.seconds, decimals: 1)) s", label: "tempo do motor", symbol: "timer")
                }

                Card {
                    SectionTitle(title: "Confiança")
                    ConfidenceBar(stats: entry.stats).frame(height: 10)
                    HStack(spacing: 18) {
                        legend(Theme.good, "Alta", entry.stats.alta)
                        legend(Theme.warn, "Média (amarelo)", entry.stats.media)
                        legend(Theme.bad, "Baixa (vermelho)", entry.stats.baixa)
                        if entry.stats.withoutAnchor > 0 { legend(.secondary, "Sem âncora", entry.stats.withoutAnchor) }
                    }
                    if entry.stats.measuredByCamera > 0 {
                        Text("\(Fmt.plural(entry.stats.measuredByCamera, "foto foi medida", "fotos foram medidas")) pela prévia da câmera (menos precisa) e \(Fmt.int(entry.stats.measuredByLightroom)) pela prévia do Lightroom.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                if !entry.cameras.isEmpty {
                    Card {
                        SectionTitle(title: "Câmeras")
                        Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                            GridRow {
                                Text("Modelo").font(.caption).foregroundStyle(.secondary)
                                Text("Fotos").font(.caption).foregroundStyle(.secondary)
                                Text("Âncoras").font(.caption).foregroundStyle(.secondary)
                                Text("Biblioteca").font(.caption).foregroundStyle(.secondary)
                            }
                            ForEach(entry.cameras, id: \.model) { c in
                                GridRow {
                                    Text(c.model)
                                    Text(Fmt.int(c.photos)).monospacedDigit()
                                    Text(Fmt.int(c.anchors)).monospacedDigit().foregroundStyle(c.anchors == 0 ? Theme.bad : Color.primary)
                                    if c.inLibrary {
                                        Pill(text: "Calibrada", color: Theme.good, symbol: "checkmark")
                                    } else {
                                        Pill(text: "Fora da biblioteca", color: Theme.warn, symbol: "exclamationmark")
                                    }
                                }
                            }
                        }
                    }
                }

                if !entry.warnings.isEmpty || entry.errors > 0 {
                    Card {
                        SectionTitle(title: "Avisos")
                        ForEach(Array(entry.warnings.enumerated()), id: \.offset) { _, w in
                            Label {
                                Text(w).fixedSize(horizontal: false, vertical: true)
                            } icon: {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warn)
                            }
                            .font(.callout)
                        }
                        if entry.errors > 0 {
                            Label("\(Fmt.plural(entry.errors, "foto não pôde", "fotos não puderam")) ser processada(s).", systemImage: "xmark.octagon.fill")
                                .foregroundStyle(Theme.bad).font(.callout)
                        }
                    }
                }

                if let folder = RunLog.folder(catalog: entry.catalog) {
                    Button {
                        model.reveal(folder)
                    } label: {
                        Label("Abrir registros detalhados do catálogo", systemImage: "doc.text.magnifyingglass")
                    }
                    .help(folder.path)
                }
            }
            .padding(28)
        }
    }

    private func legend(_ color: Color, _ label: String, _ n: Int) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).font(.callout)
            Text(Fmt.int(n)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
        }
    }
}

struct StatTile: View {
    var value: String
    var label: String
    var symbol: String

    var body: some View {
        Card(padding: 14) {
            Image(systemName: symbol).foregroundStyle(Theme.accent)
            Text(value).font(.title2.weight(.semibold).monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }
}
