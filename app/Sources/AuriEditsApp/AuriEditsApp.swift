import SwiftUI
import AppKit
import AuriCore

@main
struct AuriEditsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Auri Edits", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 980, minHeight: 640)
                .tint(Theme.accent)
                .onOpenURL { url in model.open(url) }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.reload()
                }
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Auri Edits") {
                Button("Atualizar") { model.reload() }
                    .keyboardShortcut("r", modifiers: .command)
                Divider()
                Button("Abrir pasta de dados") { model.revealSupportFolder() }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

enum SidebarItem: String, CaseIterable, Identifiable, Hashable {
    case cameras, calibration, engine, history
    var id: String { rawValue }

    var title: String {
        switch self {
        case .cameras: return "Câmeras"
        case .calibration: return "Calibração"
        case .engine: return "Ajustes do motor"
        case .history: return "Histórico"
        }
    }

    var symbol: String {
        switch self {
        case .cameras: return "camera.aperture"
        case .calibration: return "camera.filters"
        case .engine: return "slider.horizontal.3"
        case .history: return "clock.arrow.circlepath"
        }
    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: $model.sidebar) {
                Section {
                    ForEach(SidebarItem.allCases) { item in
                        Label(item.title, systemImage: item.symbol)
                            .badge(model.badge(for: item))
                            .tag(item as SidebarItem?)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
            .safeAreaInset(edge: .bottom) { SidebarFooter() }
        } detail: {
            Group {
                switch model.sidebar ?? .cameras {
                case .cameras: CamerasView()
                case .calibration: CalibrationView()
                case .engine: EngineSettingsView()
                case .history: HistoryView()
                }
            }
        }
        .alert("Não deu certo", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

struct SidebarFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            HStack(spacing: 8) {
                AppMark(size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Auri Edits").font(.callout.weight(.semibold))
                    Text("Motor \(AuriEngine.version)").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    model.revealSupportFolder()
                } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(.borderless)
                .help("Abrir a pasta de dados do Auri Edits")
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
        }
    }
}
