import SwiftUI
import AppKit
import Observation
import AuriCore

/// Uma calibração em andamento (pasta calibracao/<câmera>).
struct SessionItem: Identifiable {
    var session: CalibrationSession
    var id: String { session.folder.lastPathComponent }
    var model: String { session.model }
    var roundCount: Int { session.rounds.count }
}

/// Câmera que apareceu num casamento e não está na biblioteca.
struct SeenCamera: Identifiable, Hashable {
    var model: String
    var photos: Int
    var lastDate: Date?
    var id: String { model }
}

struct HistoryItem: Identifiable {
    var entry: HistoryEntry
    var id: String { entry.date }
}

@Observable
final class AppModel {
    var sidebar: SidebarItem? = .cameras
    var library = CameraLibrary(cameras: [])
    var settings = EngineSettings()
    var sessions: [SessionItem] = []
    var history: [HistoryItem] = []
    var seenCameras: [SeenCamera] = []

    var selectedCamera: String?
    var selectedSession: String?
    var selectedHistory: String?
    var errorMessage: String?

    init() {
        reload()
        selectedCamera = library.cameras.first?.model
    }

    // MARK: Leitura

    func reload() {
        library = Store.cameraLibrary()
        settings = Store.engineSettings()
        sessions = CalibrationStore.sessions().map { SessionItem(session: $0) }
        history = HistoryEntry.loadAll().map { HistoryItem(entry: $0) }
        seenCameras = computeSeenCameras()
        if selectedSession == nil || !sessions.contains(where: { $0.id == selectedSession }) {
            selectedSession = sessions.first?.id
        }
        if selectedHistory == nil { selectedHistory = history.first?.id }
    }

    private func computeSeenCameras() -> [SeenCamera] {
        var out = [String: SeenCamera]()
        for h in history {
            for c in h.entry.cameras where library.calibration(for: c.model) == nil {
                if out[c.model] == nil { out[c.model] = SeenCamera(model: c.model, photos: c.photos, lastDate: h.entry.parsedDate) }
            }
        }
        for s in sessions where library.calibration(for: s.model) == nil && out[s.model] == nil {
            out[s.model] = SeenCamera(model: s.model, photos: 0, lastDate: nil)
        }
        return out.values.sorted { $0.model < $1.model }
    }

    func badge(for item: SidebarItem) -> Int {
        switch item {
        case .calibration: return sessions.filter { $0.session.state.status == .aberta }.count
        case .cameras: return seenCameras.count
        default: return 0
        }
    }

    // MARK: Biblioteca de câmeras

    func camera(_ model: String) -> CameraCalibration? { library.calibration(for: model) }

    func saveLibrary() {
        do { try Store.saveCameraLibrary(library) } catch { errorMessage = "Não consegui salvar a biblioteca de câmeras: \(error.localizedDescription)" }
        seenCameras = computeSeenCameras()
    }

    /// Salva as mudanças de uma câmera. Se os números mudaram, a versão anterior vai para o histórico.
    func update(_ cam: CameraCalibration, originalModel: String) {
        guard let i = library.cameras.firstIndex(where: { $0.model == originalModel }) else { return }
        var old = library.cameras[i]
        if old.values != cam.values {
            old.replaceValues(with: cam.values, notes: cam.notes, date: Self.today())
        } else {
            old.notes = cam.notes
        }
        old.model = cam.model
        old.enabled = cam.enabled
        library.cameras[i] = old
        saveLibrary()
        selectedCamera = cam.model
    }

    func addCamera(model name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if library.calibration(for: trimmed) == nil {
            library.cameras.append(CameraCalibration(model: trimmed, notes: "Adicionada à mão", updated: Self.today()))
            saveLibrary()
        }
        selectedCamera = trimmed
    }

    func removeCamera(_ model: String) {
        library.cameras.removeAll { $0.model == model && !$0.isReference }
        saveLibrary()
        selectedCamera = library.cameras.first?.model
    }

    func makeReference(_ model: String) {
        for i in library.cameras.indices {
            let isNew = library.cameras[i].model == model
            library.cameras[i].isReference = isNew
            if isNew && !library.cameras[i].values.isZero {
                library.cameras[i].replaceValues(with: .zero, notes: "Virou a câmera de referência", date: Self.today())
            }
        }
        saveLibrary()
    }

    func restore(_ version: CalibrationVersion, for model: String) {
        guard let i = library.cameras.firstIndex(where: { $0.model == model }) else { return }
        library.cameras[i].replaceValues(with: version.values, notes: version.notes + " (restaurada)", date: Self.today())
        saveLibrary()
    }

    func restoreDefaultLibrary() {
        var lib = library
        for d in CameraLibrary.defaults.cameras {
            if let i = lib.cameras.firstIndex(where: { $0.model == d.model }) {
                var c = lib.cameras[i]
                c.replaceValues(with: d.values, notes: d.notes, date: d.updated)
                c.isReference = d.isReference
                c.enabled = true
                lib.cameras[i] = c
            } else {
                lib.cameras.append(d)
            }
        }
        library = lib
        saveLibrary()
    }

    // MARK: Calibração

    func session(_ id: String?) -> SessionItem? { sessions.first { $0.id == id } }

    /// Grava na biblioteca a calibração aprovada.
    func approve(session item: SessionItem, values: CalibrationValues, notes: String) {
        let model = item.model
        if let i = library.cameras.firstIndex(where: { $0.model == model }) {
            library.cameras[i].replaceValues(with: values, notes: notes, date: Self.today())
            library.cameras[i].enabled = true
        } else {
            var c = CameraCalibration(model: model, notes: notes, updated: Self.today())
            c.values = values
            library.cameras.append(c)
        }
        saveLibrary()
        setStatus(.aprovada, for: item)
    }

    func setStatus(_ status: CalibrationSessionState.Status, for item: SessionItem) {
        var st = item.session.state
        st.status = status
        st.date = Self.today()
        do { try Store.save(st, to: CalibrationStore.stateURL(item.session.folder)) }
        catch { errorMessage = "Não consegui salvar o estado da calibração: \(error.localizedDescription)" }
        let keep = item.id
        reload()
        selectedSession = keep
    }

    func deleteSession(_ item: SessionItem) {
        do { try FileManager.default.trashItem(at: item.session.folder, resultingItemURL: nil) }
        catch { errorMessage = "Não consegui mover para o Lixo: \(error.localizedDescription)" }
        selectedSession = nil
        reload()
    }

    // MARK: Ajustes do motor

    func saveSettings() {
        do { try Store.saveEngineSettings(settings) } catch { errorMessage = "Não consegui salvar os ajustes: \(error.localizedDescription)" }
    }

    func restoreDefaultSettings() {
        settings = EngineSettings()
        saveSettings()
    }

    // MARK: Outros

    /// auriedits://calibracao/<câmera>, aberto pelo plugin depois de gerar os pares.
    func open(_ url: URL) {
        reload()
        guard url.scheme == "auriedits" else { return }
        if url.host == "calibracao" {
            sidebar = .calibration
            let folder = url.pathComponents.dropFirst().first
            if let f = folder, sessions.contains(where: { $0.id == f }) { selectedSession = f }
            else { selectedSession = sessions.first?.id }
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func revealSupportFolder() {
        let dir = AuriPaths.supportDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([dir])
    }

    func reveal(_ url: URL) {
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            errorMessage = "A pasta não existe mais: \(url.path)"
        }
    }

    static func today() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
