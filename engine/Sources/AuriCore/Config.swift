import Foundation

// Configuração lida e gravada pela janela do plugin (abas Câmeras, Ajustes e Histórico).
// O plugin não mexe nos arquivos direto: manda as mudanças para o motor, que guarda o histórico
// de versões de cada câmera e mantém os arquivos no formato certo.

/// Tudo o que a janela mostra.
public struct ConfigSnapshot: Codable {
    public var engineVersion = AuriEngine.version
    public var library: CameraLibrary
    public var settings: EngineSettings
    public var defaults = EngineSettings()
    public var panelKeys = CalibrationValues.panelKeys
    public var history: [HistoryEntry]
    /// Dados guardados pelo Auri Edits (aba Cache).
    public var cache: [CacheItem] = []
    /// Onde ficam a calibração e os ajustes (não entram no cache).
    public var configFolder = AuriPaths.configDirectory.path

    public static func load(catalog: String? = nil, historyLimit: Int = 15) -> ConfigSnapshot {
        var s = ConfigSnapshot(library: Store.cameraLibrary(), settings: Store.engineSettings(),
                               history: Array(HistoryEntry.loadAll().prefix(historyLimit)))
        s.cache = CacheItem.all(catalog: catalog)
        return s
    }
}

/// Um grupo de arquivos que o Auri Edits guarda e que pode ser limpo (vai para o Lixo).
public struct CacheItem: Codable, Equatable {
    public var id: String
    public var name: String
    public var detail: String
    /// Aviso mostrado antes de limpar (vazio = pode limpar sem perder nada importante).
    public var warning: String
    public var bytes: Int64
    public var files: Int
    public var paths: [String]

    static func size(of url: URL) -> (Int64, Int) {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return (0, 0) }
        if !isDir.boolValue {
            let n = (try? fm.attributesOfItem(atPath: url.path)[.size] as? NSNumber)??.int64Value ?? 0
            return (n, 1)
        }
        var total: Int64 = 0, count = 0
        if let e = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) {
            for case let f as URL in e {
                let v = try? f.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                if v?.isRegularFile == true { total += Int64(v?.fileSize ?? 0); count += 1 }
            }
        }
        return (total, count)
    }

    static func make(_ id: String, _ name: String, _ detail: String, warning: String = "", _ urls: [URL]) -> CacheItem {
        var b: Int64 = 0, n = 0
        var existing = [String]()
        for u in urls {
            let (sb, sn) = size(of: u)
            if sn > 0 || FileManager.default.fileExists(atPath: u.path) { existing.append(u.path) }
            b += sb; n += sn
        }
        return CacheItem(id: id, name: name, detail: detail, warning: warning, bytes: b, files: n, paths: existing)
    }

    /// Tudo o que existe, separado entre este catálogo e os outros.
    public static func all(catalog: String?) -> [CacheItem] {
        let fm = FileManager.default
        let medidasDir = AuriPaths.supportDirectory.appendingPathComponent("medidas", isDirectory: true)
        let propDir = AuriPaths.supportDirectory.appendingPathComponent("propagadas", isDirectory: true)
        let thisMedidas = FeatureCache.url(catalog: catalog)
        let thisProp = PropagatedRecord.url(catalog: catalog)
        func others(in dir: URL, except: URL) -> [URL] {
            ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
                .filter { !$0.lastPathComponent.hasPrefix(".") && $0.lastPathComponent != except.lastPathComponent }
        }
        let antes = "Depois de editar, as fotos não podem ser medidas de novo do jeito certo. Limpe só quando o projeto estiver terminado."
        var items = [CacheItem]()
        if catalog != nil {
            items.append(make("medidas", "Medidas das fotos deste catálogo",
                              "Cor e luz de cada foto, tiradas no Analisar. São a base da escolha das âncoras.",
                              warning: antes, [thisMedidas]))
            items.append(make("propagadas", "O que foi propagado neste catálogo",
                              "Curva e tons aplicados em cada foto, para avisar de curva herdada nas âncoras.", [thisProp]))
            if let r = RunLog.folder(catalog: catalog) {
                items.append(make("registros", "Registros das últimas rodadas",
                                  "Cópia do trabalho e da resposta do motor das últimas 10 rodadas, ao lado do catálogo.", [r]))
            }
        }
        items.append(make("asShot", "Balanço de branco original (As Shot)",
                          "O As Shot de cada foto, de todos os projetos. Depois da primeira propagação o Lightroom não mostra mais esse valor.",
                          warning: "Sem ele, fotos já propagadas perdem a referência do As Shot no balanço de branco entre câmeras. Limpe só com os projetos terminados.",
                          [AuriPaths.asShotCache]))
        items.append(make("outros", "Medidas de outros catálogos",
                          "Medidas e registros de propagação de outros catálogos.",
                          warning: "Se algum desses projetos ainda estiver em andamento, ele vai precisar ser analisado de novo antes de editar.",
                          others(in: medidasDir, except: thisMedidas) + others(in: propDir, except: thisProp)))
        items.append(make("historico", "Histórico de propagações", "O resumo de cada propagação (aba Histórico).",
                          [AuriPaths.history]))
        return items
    }

    /// Manda os arquivos para o Lixo (dá para recuperar). Devolve quantos itens foram.
    /// keep = caminhos das âncoras azuis: as medidas e o As Shot delas ficam, porque uma foto já
    /// editada não pode ser medida de novo. Uma cópia do arquivo inteiro vai para o Lixo antes.
    @discardableResult
    public static func clear(ids: [String], catalog: String?, keep: Set<String> = []) -> Int {
        var n = 0
        let fm = FileManager.default
        for item in all(catalog: catalog) where ids.contains(item.id) {
            for p in item.paths {
                let url = URL(fileURLWithPath: p)
                var kept = false
                if !keep.isEmpty && (item.id == "medidas" || item.id == "asShot") {
                    // Guarda só as âncoras; a versão completa vai para o Lixo.
                    if item.id == "medidas", var c = Store.load(FeatureCache.self, from: url) {
                        c.entries = c.entries.filter { keep.contains($0.key) }
                        kept = !c.entries.isEmpty && (try? fm.trashItem(at: url, resultingItemURL: nil)) != nil
                            && (try? Store.save(c, to: url)) != nil
                    } else if item.id == "asShot", var c = Store.load(AsShotCache.self, from: url) {
                        c.entries = c.entries.filter { keep.contains($0.key) }
                        kept = !c.entries.isEmpty && (try? fm.trashItem(at: url, resultingItemURL: nil)) != nil
                            && (try? Store.save(c, to: url)) != nil
                    }
                }
                if kept || (try? fm.trashItem(at: url, resultingItemURL: nil)) != nil { n += 1 }
            }
        }
        return n
    }
}

/// Mudanças pedidas pela janela. Tudo é opcional.
public struct ConfigEdits: Decodable {
    public struct Camera: Decodable {
        public var model: String
        public var enabled: Bool?
        public var notes: String?
        public var adjustments: [String: Double]?
        public var isReference: Bool?

        enum CodingKeys: String, CodingKey { case model, enabled, notes, adjustments, isReference }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            model = try c.decode(String.self, forKey: .model)
            enabled = try? c.decodeIfPresent(Bool.self, forKey: .enabled)
            notes = try? c.decodeIfPresent(String.self, forKey: .notes)
            // O Lua grava tabela vazia como []: vale como "nenhum ajuste".
            if c.contains(.adjustments) {
                adjustments = (try? c.decode([String: Double].self, forKey: .adjustments)) ?? [:]
            }
            isReference = try? c.decodeIfPresent(Bool.self, forKey: .isReference)
        }
    }
    public var cameras: [Camera] = []
    /// Câmeras novas (entram sem calibração).
    public var add: [String] = []
    /// Câmeras que voltam para a versão anterior da calibração.
    public var restore: [String] = []
    public var remove: [String] = []
    public var settings: EngineSettings?
    public var resetSettings: Bool = false
    /// Catálogo aberto (para a aba Cache saber o que é deste projeto).
    public var catalog: String?
    /// Itens da aba Cache para mandar para o Lixo.
    public var clearCache: [String] = []
    /// Caminhos das âncoras azuis: as medidas e o As Shot delas ficam ao limpar o cache.
    public var keepPaths: [String] = []

    enum CodingKeys: String, CodingKey { case cameras, add, restore, remove, settings, resetSettings, catalog, clearCache, keepPaths }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cameras = (try? c.decodeIfPresent([Camera].self, forKey: .cameras)) ?? []
        add = (try? c.decodeIfPresent([String].self, forKey: .add)) ?? []
        restore = (try? c.decodeIfPresent([String].self, forKey: .restore)) ?? []
        remove = (try? c.decodeIfPresent([String].self, forKey: .remove)) ?? []
        settings = try? c.decodeIfPresent(EngineSettings.self, forKey: .settings)
        resetSettings = ((try? c.decodeIfPresent(Bool.self, forKey: .resetSettings)) ?? nil) ?? false
        catalog = (try? c.decodeIfPresent(String.self, forKey: .catalog)) ?? nil
        clearCache = ((try? c.decodeIfPresent([String].self, forKey: .clearCache)) ?? nil) ?? []
        keepPaths = ((try? c.decodeIfPresent([String].self, forKey: .keepPaths)) ?? nil) ?? []
    }

    /// Aplica na biblioteca. Mudança nos valores guarda a versão anterior no histórico da câmera.
    public func apply(to lib: inout CameraLibrary, date: String) {
        for m in add where !m.isEmpty && lib.calibration(for: m) == nil {
            lib.cameras.append(CameraCalibration(model: m, notes: "Adicionada pelo plugin", updated: date))
        }
        lib.cameras.removeAll { remove.contains($0.model) && !$0.isReference }
        for m in restore {
            guard let i = lib.cameras.firstIndex(where: { $0.model == m }), let prev = lib.cameras[i].history.popLast() else { continue }
            lib.cameras[i].values = prev.values
            lib.cameras[i].notes = prev.notes
            lib.cameras[i].updated = prev.date
        }
        for e in cameras {
            guard let i = lib.cameras.firstIndex(where: { $0.model == e.model }) else { continue }
            if e.isReference == true {
                for j in lib.cameras.indices { lib.cameras[j].isReference = (j == i) }
                lib.cameras[i].values = .zero
            }
            if let on = e.enabled { lib.cameras[i].enabled = on }
            if let adj = e.adjustments, !lib.cameras[i].isReference {
                var clean = [String: Double]()
                for (k, v) in adj where CalibrationValues.panelKeys.contains(k) && v.rounded() != 0 {
                    clean[k] = max(-100, min(100, v.rounded()))
                }
                var v = lib.cameras[i].values
                v.adjustments = clean; v.temperatureScale = 1; v.tintOffset = 0
                if v != lib.cameras[i].values {
                    lib.cameras[i].replaceValues(with: v, notes: e.notes ?? lib.cameras[i].notes, date: date)
                }
            }
            if let n = e.notes { lib.cameras[i].notes = n }
        }
    }
}
