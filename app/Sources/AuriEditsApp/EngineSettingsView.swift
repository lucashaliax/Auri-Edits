import SwiftUI
import AuriCore

struct EngineSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmRestore = false
    @State private var showAdvanced = false
    private let d = EngineSettings()

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Label {
                    Text("Valem para todos os catálogos e entram na próxima vez que o plugin rodar. Os valores padrão vêm do casamento teste. A divisão em cenas fica no painel do plugin, e as opções de exposição e de calibração ficam na janela do Propagar.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "info.circle").foregroundStyle(Theme.accent)
                }
                .font(.callout)
            }

            Section {
                ValueSlider(title: "Na mesma cena",
                            help: "Quanto da diferença de brilho entre a foto e a âncora é compensado quando as duas são do mesmo momento.",
                            value: $model.settings.exposureSameScene, range: 0...1, step: 0.05, defaultValue: d.exposureSameScene) {
                    "\(Fmt.number($0 * 100))%"
                }
                ValueSlider(title: "Entre cenas",
                            help: "Compensação quando a âncora é de outro momento. Baixa de propósito: luz diferente pede edição diferente, não só exposição.",
                            value: $model.settings.exposureBase, range: 0...0.6, step: 0.01, defaultValue: d.exposureBase) {
                    "\(Fmt.number($0 * 100))%"
                }
                ValueSlider(title: "Duração de um momento",
                            help: "Até quanto tempo depois da âncora uma foto ainda conta como “mesma cena” para exposição e balanço de branco.",
                            value: minutes($model.settings.sceneWindowSeconds), range: 1...30, step: 1, defaultValue: d.sceneWindowSeconds / 60) {
                    "\(Fmt.number($0)) min"
                }
                ValueSlider(title: "Limite de ajuste",
                            help: "O máximo que o plugin mexe na exposição de uma foto em relação à âncora.",
                            value: $model.settings.exposureLimit, range: 0.25...2, step: 0.05, defaultValue: d.exposureLimit) {
                    "\(Fmt.number($0, decimals: 2)) EV"
                }
            } header: {
                SectionTitle(title: "Exposição", subtitle: "Como o brilho é ajustado foto a foto.")
            }

            Section {
                ValueSlider(title: "Acompanhar a cor da luz entre cenas",
                            help: "Zero mantém o balanço de branco da âncora. Mais alto deixa a foto seguir um pouco a luz quando a âncora é de outro momento.",
                            value: $model.settings.whiteBalanceSlope, range: 0...0.3, step: 0.01, defaultValue: d.whiteBalanceSlope) {
                    Fmt.number($0, decimals: 2)
                }
            } header: {
                SectionTitle(title: "Balanço de branco")
            }

            Section {
                ValueSlider(title: "Alta até",
                            help: "Nota de distância abaixo da qual a foto fica sem rótulo (confiança alta).",
                            value: $model.settings.highConfidenceBelow, range: 0.5...5, step: 0.1, defaultValue: d.highConfidenceBelow) {
                    Fmt.number($0, decimals: 1)
                }
                ValueSlider(title: "Média até",
                            help: "Entre a alta e este valor a foto fica amarela; acima, vermelha.",
                            value: $model.settings.mediumConfidenceBelow, range: 1...12, step: 0.1, defaultValue: d.mediumConfidenceBelow) {
                    Fmt.number($0, decimals: 1)
                }
                if model.settings.mediumConfidenceBelow <= model.settings.highConfidenceBelow {
                    Label("O limite da média precisa ser maior que o da alta.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.warn).font(.callout)
                }
            } header: {
                SectionTitle(title: "Confiança", subtitle: "Define o que fica amarelo (vale uma olhada) e vermelho (revisar).")
            }

            Section {
                DisclosureGroup("Como o plugin escolhe a âncora de cada foto", isExpanded: $showAdvanced) {
                    ValueSlider(title: "Peso do tempo", help: "Quanto cada minuto de distância conta.",
                                value: $model.settings.minuteWeight, range: 0...0.5, step: 0.01, defaultValue: d.minuteWeight) { Fmt.number($0, decimals: 2) }
                    ValueSlider(title: "Tempo máximo considerado", help: "Depois disso, a distância no tempo para de crescer.",
                                value: $model.settings.maxMinutes, range: 10...240, step: 5, defaultValue: d.maxMinutes) { "\(Fmt.number($0)) min" }
                    ValueSlider(title: "Peso do histograma", value: $model.settings.histogramWeight, range: 0...8, step: 0.1,
                                defaultValue: d.histogramWeight) { Fmt.number($0, decimals: 1) }
                    ValueSlider(title: "Peso da cor da luz", value: $model.settings.colorWeight, range: 0...8, step: 0.1,
                                defaultValue: d.colorWeight) { Fmt.number($0, decimals: 1) }
                    ValueSlider(title: "Peso do brilho", value: $model.settings.brightnessWeight, range: 0...2, step: 0.05,
                                defaultValue: d.brightnessWeight) { Fmt.number($0, decimals: 2) }
                    ValueSlider(title: "Penalidade de flash diferente", value: $model.settings.flashPenalty, range: 0...6, step: 0.1,
                                defaultValue: d.flashPenalty) { Fmt.number($0, decimals: 1) }
                    ValueSlider(title: "Penalidade de outra câmera",
                                help: "Âncora de outra câmera só entra quando não há uma da mesma, e com esta penalidade.",
                                value: $model.settings.otherCameraPenalty, range: 0...8, step: 0.1,
                                defaultValue: d.otherCameraPenalty) { Fmt.number($0, decimals: 1) }
                }
            } header: {
                SectionTitle(title: "Avançado", subtitle: "Mexa só se algo estiver claramente errado nos testes.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Ajustes do motor")
        .navigationSubtitle(model.settings == d ? "Valores padrão" : "Valores personalizados")
        .onChange(of: model.settings) { _, _ in model.saveSettings() }
        .toolbar {
            ToolbarItem {
                Button {
                    confirmRestore = true
                } label: {
                    Label("Restaurar padrões", systemImage: "arrow.uturn.backward")
                }
                .disabled(model.settings == d)
                .help("Voltar todos os ajustes aos valores do casamento teste")
            }
        }
        .confirmationDialog("Restaurar todos os ajustes padrão?", isPresented: $confirmRestore) {
            Button("Restaurar") { model.restoreDefaultSettings() }
        }
    }

    private func minutes(_ seconds: Binding<Double>) -> Binding<Double> {
        Binding(get: { seconds.wrappedValue / 60 }, set: { seconds.wrappedValue = $0 * 60 })
    }
}
