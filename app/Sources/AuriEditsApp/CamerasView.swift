import SwiftUI
import AuriCore

struct CamerasView: View {
    @Environment(AppModel.self) private var model
    @State private var showAdd = false
    @State private var confirmDefaults = false

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            List(selection: $model.selectedCamera) {
                Section("Biblioteca") {
                    ForEach(model.library.cameras, id: \.model) { cam in
                        CameraRow(camera: cam).tag(cam.model as String?)
                    }
                }
                if !model.seenCameras.isEmpty {
                    Section("Sem calibração") {
                        ForEach(model.seenCameras) { seen in
                            SeenCameraRow(camera: seen).tag(("seen:" + seen.model) as String?)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .frame(width: 280)

            Divider()

            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Câmeras")
        .navigationSubtitle(Fmt.plural(model.library.cameras.count, "câmera na biblioteca", "câmeras na biblioteca"))
        .toolbar {
            ToolbarItemGroup {
                Button {
                    showAdd = true
                } label: {
                    Label("Adicionar câmera", systemImage: "plus")
                }
                .help("Adicionar uma câmera à biblioteca")
                Menu {
                    Button("Restaurar valores do casamento teste (R, R8, 6D)…") { confirmDefaults = true }
                    Button("Mostrar arquivo da biblioteca") { model.reveal(AuriPaths.cameras) }
                } label: {
                    Label("Mais", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showAdd) { AddCameraSheet() }
        .confirmationDialog("Restaurar os valores do casamento teste?", isPresented: $confirmDefaults) {
            Button("Restaurar") { model.restoreDefaultLibrary() }
        } message: {
            Text("A EOS R volta a ser a referência e a R8 e a 6D voltam aos valores aprovados em dezembro. Os valores atuais ficam guardados em “Versões anteriores”.")
        }
    }

    @ViewBuilder private var detail: some View {
        if let sel = model.selectedCamera {
            if sel.hasPrefix("seen:") {
                SeenCameraDetail(modelName: String(sel.dropFirst(5)))
            } else if let cam = model.camera(sel) {
                CameraEditor(original: cam)
                    .id("\(cam.model)|\(cam.updated)|\(cam.history.count)|\(cam.isReference)")
            } else {
                EmptyStateView(symbol: "camera", title: "Escolha uma câmera", message: "Selecione uma câmera na lista para ver e ajustar a calibração.")
            }
        } else {
            EmptyStateView(symbol: "camera", title: "Escolha uma câmera", message: "Selecione uma câmera na lista para ver e ajustar a calibração.")
        }
    }
}

struct CameraRow: View {
    var camera: CameraCalibration

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(color.opacity(0.15))
                Image(systemName: camera.isReference ? "star.fill" : "camera.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(color)
            }
            .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(camera.model).font(.body.weight(.medium))
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 3)
    }

    private var color: Color {
        if camera.isReference { return Theme.accent }
        return camera.enabled ? Theme.good : .secondary
    }

    private var subtitle: String {
        if camera.isReference { return "Câmera de referência" }
        if !camera.enabled { return "Desativada" }
        if camera.values.isZero { return "Sem correção" }
        return "Calibrada · \(Fmt.day(camera.updated))"
    }
}

struct SeenCameraRow: View {
    var camera: SeenCamera

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Theme.warn.opacity(0.15))
                Image(systemName: "exclamationmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.warn)
            }
            .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(camera.model).font(.body.weight(.medium))
                Text(camera.photos > 0 ? Fmt.plural(camera.photos, "foto no último casamento", "fotos no último casamento") : "Calibração em andamento")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }
}

// MARK: - Edição de uma câmera

struct CameraEditor: View {
    @Environment(AppModel.self) private var model
    let original: CameraCalibration
    @State private var draft: CameraCalibration
    @State private var confirmRemove = false
    @State private var confirmReference = false

    init(original: CameraCalibration) {
        self.original = original
        _draft = State(initialValue: original)
    }

    private var dirty: Bool {
        draft.values != original.values || draft.notes != original.notes || draft.enabled != original.enabled
    }

    private var tempPercent: Binding<Double> {
        Binding(get: { (draft.temperatureScale - 1) * 100 },
                set: { draft.temperatureScale = ((1 + $0 / 100) * 1000).rounded() / 1000 })
    }

    private func adjustment(_ key: String) -> Binding<Double> {
        Binding(get: { draft.adjustments[key] ?? 0 },
                set: { draft.adjustments[key] = $0 == 0 ? nil : $0.rounded() })
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Theme.accent.opacity(0.14))
                        Image(systemName: original.isReference ? "star.fill" : "camera.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Theme.accent)
                    }
                    .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(original.model).font(.title2.weight(.semibold))
                        HStack(spacing: 6) {
                            if original.isReference {
                                Pill(text: "Referência", color: Theme.accent, symbol: "star.fill")
                            } else if !draft.enabled {
                                Pill(text: "Desativada", color: .secondary)
                            } else {
                                Pill(text: "Calibrada", color: Theme.good, symbol: "checkmark")
                            }
                            if !original.updated.isEmpty {
                                Text("Atualizada em \(Fmt.day(original.updated))").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Spacer()
                    if !original.isReference {
                        Toggle("Usar", isOn: $draft.enabled)
                            .toggleStyle(.switch)
                            .help("Desligado: as fotos desta câmera são propagadas sem correção de cor")
                    }
                }
                .padding(.vertical, 4)
            }

            if original.isReference {
                Section {
                    Label {
                        Text("Todas as outras câmeras são calibradas para ficar com a cor desta. Ela nunca recebe correção, e o seu preset foi feito nela.")
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "info.circle").foregroundStyle(Theme.accent)
                    }
                }
            } else {
                Section {
                    ValueSlider(title: "Temperatura", help: "Multiplica a temperatura da edição. Positivo deixa a câmera mais quente.",
                                value: tempPercent, range: -15...15, step: 0.5, defaultValue: 0) { v in
                        "\(Fmt.number(v, decimals: abs(v.rounded() - v) > 0.01 ? 1 : 0, signed: true))%"
                    }
                    ValueSlider(title: "Tint", help: "Soma no tint. Negativo puxa para o verde (tira magenta).",
                                value: $draft.tintOffset, range: -30...30, step: 1, defaultValue: 0) { Fmt.number($0, signed: true) }
                } header: {
                    SectionTitle(title: "Balanço de branco", subtitle: "Corrige a cor dos brancos em relação à câmera de referência.")
                }

                Section {
                    ForEach(CalibrationValues.panelKeys, id: \.self) { key in
                        ValueSlider(title: Fmt.panelName(key), value: adjustment(key), range: -50...50, step: 1, defaultValue: 0) {
                            Fmt.number($0, signed: true)
                        }
                    }
                } header: {
                    SectionTitle(title: "Painel Calibração do Lightroom",
                                 subtitle: "Somado ao que a âncora já tem. A pele responde sobretudo à Primária Vermelha.")
                }
            }

            Section("Notas") {
                TextField("De onde vieram estes valores", text: $draft.notes, axis: .vertical)
                    .lineLimit(2...5)
            }

            if !original.history.isEmpty {
                Section("Versões anteriores") {
                    ForEach(Array(original.history.enumerated().reversed()), id: \.offset) { _, v in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Fmt.summary(v.values)).font(.callout)
                                Text([Fmt.day(v.date), v.notes].filter { !$0.isEmpty && $0 != "—" }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                            Spacer()
                            Button("Restaurar") { model.restore(v, for: original.model) }
                                .controlSize(.small)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            if dirty {
                HStack {
                    Image(systemName: "pencil.circle.fill").foregroundStyle(Theme.accent)
                    Text("Alterações não salvas").font(.callout)
                    Spacer()
                    Button("Descartar") { draft = original }
                    Button("Salvar") { model.update(draft, originalModel: original.model) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut("s", modifiers: .command)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.bar)
            }
        }
        .toolbar {
            ToolbarItem {
                Menu {
                    if !original.isReference {
                        Button("Usar como câmera de referência…") { confirmReference = true }
                        Divider()
                        Button("Remover da biblioteca…", role: .destructive) { confirmRemove = true }
                    }
                } label: {
                    Label("Ações da câmera", systemImage: "camera.badge.ellipsis")
                }
                .disabled(original.isReference)
            }
        }
        .confirmationDialog("Remover \(original.model) da biblioteca?", isPresented: $confirmRemove) {
            Button("Remover", role: .destructive) { model.removeCamera(original.model) }
        } message: {
            Text("As fotos desta câmera passam a ser propagadas sem correção de cor, e o painel do plugin vai avisar que ela está sem calibração.")
        }
        .confirmationDialog("Usar \(original.model) como referência?", isPresented: $confirmReference) {
            Button("Usar como referência") { model.makeReference(original.model) }
        } message: {
            Text("A calibração das outras câmeras foi medida contra a referência atual. Depois da troca, recalibre todas as outras câmeras.")
        }
    }
}

// MARK: - Câmera vista sem calibração

struct SeenCameraDetail: View {
    @Environment(AppModel.self) private var model
    var modelName: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.warn.opacity(0.15))
                        Image(systemName: "camera.fill").font(.system(size: 22)).foregroundStyle(Theme.warn)
                    }
                    .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(modelName).font(.title2.weight(.semibold))
                        Pill(text: "Sem calibração", color: Theme.warn, symbol: "exclamationmark.triangle.fill")
                    }
                }

                Card {
                    SectionTitle(title: "Como calibrar",
                                 subtitle: "A calibração é medida em fotos tiradas quase no mesmo instante por esta câmera e pela câmera de referência.")
                    VStack(alignment: .leading, spacing: 10) {
                        StepLine(number: 1, text: "Num casamento em que as duas câmeras fotografaram juntas, edite as âncoras e propague como sempre.")
                        StepLine(number: 2, text: "No Lightroom, abra Auri Edits… e clique em Calibrar câmera… (no grupo Câmeras).")
                        StepLine(number: 3, text: "Este app abre na tela Calibração com a proposta. Confira o antes e depois e aprove.")
                    }
                }

                if let s = model.sessions.first(where: { $0.model == modelName }) {
                    Button {
                        model.selectedSession = s.id
                        model.sidebar = .calibration
                    } label: {
                        Label("Ver calibração em andamento", systemImage: "arrow.right.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }

                Card {
                    SectionTitle(title: "Sem pares simultâneos?",
                                 subtitle: "Dá para adicionar a câmera sem correção e ajustar os valores à mão depois, olhando as fotos no Lightroom.")
                    Button("Adicionar sem correção") { model.addCamera(model: modelName) }
                }
            }
            .padding(28)
            .frame(maxWidth: 640, alignment: .leading)
        }
    }
}

struct StepLine: View {
    var number: Int
    var text: String
    var done = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            ZStack {
                Circle().fill(done ? Theme.good : Theme.accent.opacity(0.15)).frame(width: 22, height: 22)
                if done {
                    Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(.white)
                } else {
                    Text("\(number)").font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                }
            }
            .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 4 }
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Adicionar câmera

struct AddCameraSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Adicionar câmera").font(.title3.weight(.semibold))
            Text("Use o nome exatamente como aparece no Lightroom, no painel Metadados (campo Câmera). A câmera entra sem correção; calibre depois.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Ex.: Canon EOS R6 Mark II", text: $name)
                .textFieldStyle(.roundedBorder)
            if !model.seenCameras.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Vistas nos casamentos").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        ForEach(model.seenCameras) { s in
                            Button(s.model) { name = s.model }.controlSize(.small)
                        }
                    }
                }
            }
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Adicionar") {
                    model.addCamera(model: name)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 460)
    }
}
