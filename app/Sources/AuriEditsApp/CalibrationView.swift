import SwiftUI
import AppKit
import AuriCore

struct CalibrationView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            if model.sessions.isEmpty {
                EmptyStateView(symbol: "camera.filters", title: "Nenhuma calibração ainda",
                               message: "No Lightroom, abra Auri Edits… e clique em Calibrar câmera… num casamento em que a câmera nova e a câmera de referência fotografaram juntas. Os pares aparecem aqui sozinhos.")
            } else {
                HStack(spacing: 0) {
                    List(selection: $model.selectedSession) {
                        ForEach(model.sessions) { s in
                            SessionRow(item: s).tag(s.id as String?)
                        }
                    }
                    .listStyle(.inset)
                    .frame(width: 280)
                    Divider()
                    if let item = model.session(model.selectedSession), let latest = item.session.latest {
                        SessionDetail(item: item, round: latest.round, folder: latest.folder)
                            .id("\(item.id)|\(latest.round.round)")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        EmptyStateView(symbol: "camera.filters", title: "Escolha uma calibração", message: "Selecione uma câmera na lista.")
                    }
                }
            }
        }
        .navigationTitle("Calibração")
        .navigationSubtitle("Câmeras novas comparadas com a câmera de referência")
        .toolbar {
            ToolbarItem {
                Button {
                    model.reload()
                } label: {
                    Label("Atualizar", systemImage: "arrow.clockwise")
                }
                .help("Procurar pares novos gerados pelo plugin")
            }
        }
    }
}

struct SessionRow: View {
    var item: SessionItem

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(color.opacity(0.15))
                Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(color)
            }
            .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.model).font(.body.weight(.medium))
                Text("\(label) · rodada \(item.session.latest?.round.round ?? 1)").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }

    private var color: Color {
        switch item.session.state.status {
        case .aberta: return Theme.accent
        case .aprovada: return Theme.good
        case .descartada: return .secondary
        }
    }
    private var symbol: String {
        switch item.session.state.status {
        case .aberta: return "hourglass"
        case .aprovada: return "checkmark"
        case .descartada: return "xmark"
        }
    }
    private var label: String {
        switch item.session.state.status {
        case .aberta: return "Aguardando aprovação"
        case .aprovada: return "Aprovada"
        case .descartada: return "Descartada"
        }
    }
}

// MARK: - Medição

struct PairAnalysis: Identifiable {
    let id: Int
    let pair: CalibrationRound.Pair
    let new: RGBImage
    let refImage: NSImage
    let newImage: NSImage
    let measurement: PairMeasurement
}

enum ImageBridge {
    static func nsImage(_ img: RGBImage) -> NSImage {
        guard let cg = ImageLoader.cgImage(img) else { return NSImage() }
        return NSImage(cgImage: cg, size: NSSize(width: img.width, height: img.height))
    }
}

private struct SimulationKey: Equatable {
    var values: CalibrationValues
    var count: Int
}

struct SessionDetail: View {
    @Environment(AppModel.self) private var model
    let item: SessionItem
    let round: CalibrationRound
    let folder: URL

    @State private var pairs: [PairAnalysis] = []
    @State private var loading = true
    @State private var failed = 0
    @State private var excluded: Set<Int> = []
    @State private var draft = CalibrationValues.zero
    @State private var simulated: [Int: NSImage] = [:]
    @State private var showAfter = true
    @State private var confirmDiscard = false

    private var reference: String { round.reference }
    private var shortNew: String { Fmt.shortModel(round.model) }
    private var shortRef: String { Fmt.shortModel(round.reference) }

    private var estimate: CalibrationEstimate? {
        CalibrationEstimator.estimate(applied: round.applied,
                                      pairs: pairs.filter { !excluded.contains($0.id) }.map(\.measurement))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                steps
                if loading {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Medindo \(Fmt.plural(round.pairs.count, "par", "pares"))…").foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 30)
                    .frame(maxWidth: .infinity)
                } else if pairs.isEmpty {
                    Card {
                        Label("Não consegui abrir as imagens desta rodada.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.bad)
                        Text("Gere os pares de novo pelo plugin (Calibrar câmera…).").foregroundStyle(.secondary)
                    }
                } else {
                    if let e = estimate {
                        HStack(alignment: .top, spacing: 16) {
                            findings(e)
                            proposal(e)
                        }
                    } else {
                        Card {
                            Label("Nenhum par tem brancos ou pele suficientes para medir.", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.warn)
                            Text("Gere os pares num trecho com pessoas e alguma coisa branca (vestido, camisa, parede).").foregroundStyle(.secondary)
                        }
                    }
                    pairsSection
                }
            }
            .padding(28)
        }
        .safeAreaInset(edge: .bottom) { bottomBar }
        .task { await load() }
        .task(id: SimulationKey(values: draft, count: pairs.count)) { await simulate() }
        .confirmationDialog("Descartar esta calibração?", isPresented: $confirmDiscard) {
            Button("Descartar", role: .destructive) { model.setStatus(.descartada, for: item) }
            Button("Descartar e mover os pares para o Lixo", role: .destructive) { model.deleteSession(item) }
        } message: {
            Text("A biblioteca de câmeras não muda.")
        }
    }

    // MARK: Cabeçalho

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text(round.model).font(.title.weight(.semibold))
                    statusPill
                }
                Text("Rodada \(round.round) · \(Fmt.day(round.date)) · \(Fmt.catalogName(round.catalog)) · comparada com a \(reference)")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                model.reveal(folder)
            } label: {
                Label("Mostrar pares", systemImage: "folder")
            }
            Button(role: .destructive) {
                confirmDiscard = true
            } label: {
                Label("Descartar", systemImage: "trash")
            }
            .disabled(item.session.state.status == .descartada)
        }
    }

    @ViewBuilder private var statusPill: some View {
        switch item.session.state.status {
        case .aberta: Pill(text: "Aguardando aprovação", color: Theme.accent, symbol: "hourglass")
        case .aprovada: Pill(text: "Aprovada", color: Theme.good, symbol: "checkmark")
        case .descartada: Pill(text: "Descartada", color: .secondary, symbol: "xmark")
        }
    }

    private var steps: some View {
        let approved = item.session.state.status == .aprovada
        let checked = estimate?.withinTolerance == true && round.round > 1
        return Card(padding: 14) {
            HStack(alignment: .top, spacing: 0) {
                StepChip(number: 1, title: "Pares", detail: "gerados no Lightroom", state: .done)
                StepDivider()
                StepChip(number: 2, title: "Medição", detail: loading ? "em andamento" : "pronta", state: loading ? .current : .done)
                StepDivider()
                StepChip(number: 3, title: "Aprovar", detail: "salva na biblioteca", state: approved || checked ? .done : (loading ? .todo : .current))
                StepDivider()
                StepChip(number: 4, title: "Conferir", detail: "propagar e medir de novo", state: checked ? .done : (approved ? .current : .todo))
            }
        }
    }

    // MARK: Resultado

    private func findings(_ e: CalibrationEstimate) -> some View {
        Card {
            SectionTitle(title: "O que a medição mostra")
            if e.withinTolerance {
                Label("A \(shortNew) já está igual à \(shortRef), dentro da margem de medição.", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Theme.good)
                    .font(.callout.weight(.medium))
            }
            FindingLine(symbol: "circle.lefthalf.filled", title: "Brancos", text: whitesText(e), detail: "Δa \(Fmt.number(e.medianDeltaA, decimals: 1, signed: true)) · Δb \(Fmt.number(e.medianDeltaB, decimals: 1, signed: true))")
            FindingLine(symbol: "person.fill", title: "Pele e tons quentes", text: skinText(e), detail: "matiz \(Fmt.number(e.medianDeltaHue, decimals: 1, signed: true))° · croma \(Fmt.number((e.medianChromaRatio - 1) * 100, signed: true))%")
            Divider()
            HStack(spacing: 8) {
                qualityPill(e.quality)
                Text("\(Fmt.plural(e.usedPairs, "par usado", "pares usados")) de \(pairs.count)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(qualityText(e.quality)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private func proposal(_ e: CalibrationEstimate) -> some View {
        Card {
            HStack {
                SectionTitle(title: "Calibração proposta", subtitle: "Aplicada por cima da edição de cada foto da \(shortNew).")
                Spacer()
                if draft != e.proposed {
                    Button("Voltar à proposta") { draft = e.proposed }.controlSize(.small)
                }
            }
            ValueSlider(title: "Temperatura", value: tempBinding, range: -15...15, step: 0.5, defaultValue: nil) { v in
                "\(Fmt.number(v, decimals: abs(v.rounded() - v) > 0.01 ? 1 : 0, signed: true))%"
            }
            ValueSlider(title: "Tint", value: $draft.tintOffset, range: -30...30, step: 1) { Fmt.number($0, signed: true) }
            ValueSlider(title: "Primária Vermelha · Matiz", value: adjBinding("RedHue"), range: -40...40, step: 1) { Fmt.number($0, signed: true) }
            ValueSlider(title: "Primária Vermelha · Saturação", value: adjBinding("RedSaturation"), range: -40...40, step: 1) { Fmt.number($0, signed: true) }
            Divider()
            HStack(alignment: .firstTextBaseline) {
                Text("Nas fotos desta rodada:").font(.caption).foregroundStyle(.secondary)
                Text(Fmt.summary(round.applied)).font(.caption)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var tempBinding: Binding<Double> {
        Binding(get: { (draft.temperatureScale - 1) * 100 },
                set: { draft.temperatureScale = ((1 + $0 / 100) * 1000).rounded() / 1000 })
    }

    private func adjBinding(_ key: String) -> Binding<Double> {
        Binding(get: { draft.adjustments[key] ?? 0 }, set: { draft.adjustments[key] = $0.rounded() })
    }

    // MARK: Pares

    private var pairsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(title: "Pares", subtitle: "À esquerda a \(shortRef), à direita a \(shortNew). O depois é uma simulação da proposta; a conferência de verdade é no Lightroom.")
                Spacer()
                Picker("", selection: $showAfter) {
                    Text("Antes").tag(false)
                    Text("Depois").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 180)
            }
            ForEach(pairs) { p in
                PairCard(analysis: p, after: showAfter ? simulated[p.id] : nil, shortRef: shortRef, shortNew: shortNew,
                         included: Binding(get: { !excluded.contains(p.id) },
                                           set: { if $0 { excluded.remove(p.id) } else { excluded.insert(p.id) }; resetDraft() }))
            }
            if failed > 0 {
                Text("\(Fmt.plural(failed, "par não pôde", "pares não puderam")) ser aberto(s).").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Barra de baixo

    @ViewBuilder private var bottomBar: some View {
        if !loading, let e = estimate {
            HStack(spacing: 12) {
                switch item.session.state.status {
                case .aprovada:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good)
                    Text("Salva na biblioteca. Para conferir: no Lightroom, propague de novo e clique em Calibrar câmera.")
                        .font(.callout)
                    Spacer()
                    Button("Ver na biblioteca") {
                        model.selectedCamera = round.model
                        model.sidebar = .cameras
                    }
                case .descartada:
                    Image(systemName: "xmark.circle").foregroundStyle(.secondary)
                    Text("Descartada. A biblioteca não mudou.").font(.callout)
                    Spacer()
                    Button("Reabrir") { model.setStatus(.aberta, for: item) }
                case .aberta:
                    Image(systemName: "info.circle").foregroundStyle(Theme.accent)
                    Text(e.withinTolerance ? "Nada a corrigir: pode aprovar para registrar a conferência."
                                           : "Confira o antes e depois. Ao aprovar, a próxima propagação já usa estes valores.")
                        .font(.callout)
                    Spacer()
                    Button("Aprovar e salvar na biblioteca") { approve() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(.bar)
        }
    }

    // MARK: Ações

    private func approve() {
        let names = pairs.filter { !excluded.contains($0.id) }.prefix(4)
            .map { "\(stem($0.pair.ref.name))/\(stem($0.pair.new.name))" }.joined(separator: ", ")
        let n = pairs.count - excluded.count
        let notes = "Calibração automática, rodada \(round.round), \(Fmt.plural(n, "par", "pares")) (\(names)\(n > 4 ? "…" : ""))"
        model.approve(session: item, values: CalibrationEstimator.rounded(draft), notes: notes)
    }

    private func stem(_ s: String) -> String { (s as NSString).deletingPathExtension }

    private func resetDraft() {
        if let e = estimate { draft = e.proposed }
    }

    private func load() async {
        let folder = self.folder, round = self.round
        let result: ([PairAnalysis], Int) = await Task.detached(priority: .userInitiated) {
            var out = [PairAnalysis](), bad = 0
            for (i, p) in round.pairs.enumerated() {
                let rp = folder.appendingPathComponent(p.ref.render).path
                let np = folder.appendingPathComponent(p.new.render).path
                guard let r = try? ImageLoader.loadRGB(path: rp, maxSide: 900),
                      let n = try? ImageLoader.loadRGB(path: np, maxSide: 900) else { bad += 1; continue }
                out.append(PairAnalysis(id: i, pair: p, new: n, refImage: ImageBridge.nsImage(r), newImage: ImageBridge.nsImage(n),
                                        measurement: PairMeasurement.measure(ref: r, new: n)))
            }
            return (out, bad)
        }.value
        pairs = result.0
        failed = result.1
        // Pares sem nada para medir começam desmarcados.
        excluded = Set(pairs.filter { !$0.measurement.isUsable }.map(\.id))
        if item.session.state.status == .aprovada, let cam = model.camera(round.model) {
            draft = cam.values
        } else {
            draft = estimate?.proposed ?? round.applied
        }
        loading = false
    }

    private func simulate() async {
        guard !pairs.isEmpty else { return }
        try? await Task.sleep(nanoseconds: 150_000_000)
        if Task.isCancelled { return }
        let from = round.applied, to = draft
        let input = pairs.map { ($0.id, $0.new) }
        let images: [Int: NSImage] = await Task.detached(priority: .userInitiated) {
            var out = [Int: NSImage]()
            for (id, img) in input {
                out[id] = ImageBridge.nsImage(CalibrationPreview.simulate(img, from: from, to: to))
            }
            return out
        }.value
        if Task.isCancelled { return }
        simulated = images
    }

    // MARK: Textos

    private func whitesText(_ e: CalibrationEstimate) -> String {
        var parts = [String]()
        if e.medianDeltaA > 0.3 { parts.append("mais magenta") } else if e.medianDeltaA < -0.3 { parts.append("mais verdes") }
        if e.medianDeltaB > 0.3 { parts.append("mais quentes") } else if e.medianDeltaB < -0.3 { parts.append("mais frios") }
        if parts.isEmpty { return "Iguais aos da \(shortRef)." }
        return "Na \(shortNew), os brancos saem " + parts.joined(separator: " e ") + " que na \(shortRef)."
    }

    private func skinText(_ e: CalibrationEstimate) -> String {
        var parts = [String]()
        let h = e.medianDeltaHue
        if h < -1 { parts.append("puxada \(Fmt.number(-h, decimals: 0))° para o vermelho") }
        else if h > 1 { parts.append("puxada \(Fmt.number(h, decimals: 0))° para o amarelo") }
        let c = (e.medianChromaRatio - 1) * 100
        if c > 4 { parts.append("\(Fmt.number(c))% mais saturada") } else if c < -4 { parts.append("\(Fmt.number(-c))% menos saturada") }
        if parts.isEmpty { return "Igual à da \(shortRef)." }
        return "A pele sai " + parts.joined(separator: " e ") + "."
    }

    private func qualityPill(_ q: CalibrationQuality) -> some View {
        switch q {
        case .boa: return Pill(text: "Medição boa", color: Theme.good, symbol: "checkmark")
        case .razoavel: return Pill(text: "Medição razoável", color: Theme.warn, symbol: "minus")
        case .fraca: return Pill(text: "Medição fraca", color: Theme.bad, symbol: "exclamationmark")
        }
    }

    private func qualityText(_ q: CalibrationQuality) -> String {
        switch q {
        case .boa: return "Os pares concordam entre si."
        case .razoavel: return "Os pares discordam um pouco. Olhe o antes e depois e desmarque pares de enquadramentos muito diferentes."
        case .fraca: return "Poucos pares ou pares muito diferentes. Vale gerar pares de outro momento antes de aprovar."
        }
    }
}

// MARK: - Peças

struct FindingLine: View {
    var symbol: String
    var title: String
    var text: String
    var detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold))
                Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
                Text(detail).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }
}

struct PairCard: View {
    let analysis: PairAnalysis
    let after: NSImage?
    let shortRef: String
    let shortNew: String
    @Binding var included: Bool

    var body: some View {
        Card(padding: 12) {
            HStack(spacing: 10) {
                photo(analysis.refImage, caption: "\(shortRef) · \(analysis.pair.ref.name)")
                photo(after ?? analysis.newImage, caption: "\(shortNew) · \(analysis.pair.new.name)\(after != nil ? " · depois" : "")")
            }
            HStack(spacing: 12) {
                Toggle("Usar este par", isOn: $included).toggleStyle(.checkbox)
                Text(measureText).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                if let s = analysis.pair.seconds {
                    Text("\(Fmt.number(s)) s de diferença").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .opacity(included ? 1 : 0.55)
    }

    private var measureText: String {
        let m = analysis.measurement
        var parts = [String]()
        parts.append(m.usableWhites ? "brancos Δa \(Fmt.number(m.deltaA, decimals: 1, signed: true)) Δb \(Fmt.number(m.deltaB, decimals: 1, signed: true))" : "sem brancos")
        parts.append(m.usableWarm ? "pele \(Fmt.number(m.deltaHue, decimals: 1, signed: true))°" : "sem pele")
        return parts.joined(separator: " · ")
    }

    private func photo(_ img: NSImage, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(nsImage: img)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: 300)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

enum StepState { case done, current, todo }

struct StepChip: View {
    var number: Int
    var title: String
    var detail: String
    var state: StepState

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ZStack {
                Circle().fill(fill).frame(width: 24, height: 24)
                if state == .done {
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                } else {
                    Text("\(number)").font(.caption.weight(.bold)).foregroundStyle(state == .current ? Color.white : Color.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.callout.weight(.semibold)).foregroundStyle(state == .todo ? Color.secondary : Color.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fill: Color {
        switch state {
        case .done: return Theme.good
        case .current: return Theme.accent
        case .todo: return Color.secondary.opacity(0.2)
        }
    }
}

struct StepDivider: View {
    var body: some View {
        Rectangle().fill(Color.secondary.opacity(0.25)).frame(width: 24, height: 1).padding(.top, 12).padding(.horizontal, 4)
    }
}
