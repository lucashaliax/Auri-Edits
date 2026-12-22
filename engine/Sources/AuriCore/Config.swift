import Foundation

// Configuração lida e gravada pelas Preferências do plugin (câmeras, histórico e cache).
// O plugin não mexe nos arquivos direto: manda as mudanças para o motor, que guarda o histórico
// de versões de cada câmera e mantém os arquivos no formato certo.

/// Tudo o que a janela mostra.
public struct ConfigSnapshot: Codable {
    public var library: CameraLibrary
    public var history: [HistoryEntry]
    /// Dados guardados pelo Auri Edits (Limpar cache).
    public var cache: [CacheItem]

    public static func load(catalog: String? = nil, historyLimit: Int = 15) -> ConfigSnapshot {
        ConfigSnapshot(library: Store.cameraLibrary(), history: Array(HistoryEntry.loadAll().prefix(historyLimit)),
                       cache: CacheItem.all(catalog: catalog))
    }
}

/// Um grupo de arquivos que o Auri Edits guarda e que pode ser limpo (vai para o Lixo).
public struct CacheItem: Codable, Equatable {
    public var id: String
    public var bytes: Int64
    public var paths: [String]

    /// Manda para o Lixo. Os testes trocam, para não encher o Lixo do usuário.
    static var trash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }

    static func size(of url: URL) -> Int64 {
        let fm = FileManager.default
        func bytes(_ u: URL) -> Int64 { ((try? fm.attributesOfItem(atPath: u.path)[.size]) as? NSNumber)?.int64Value ?? 0 }
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        guard isDir.boolValue, let e = fm.enumerator(at: url, includingPropertiesForKeys: nil) else { return bytes(url) }
        return e.reduce(0) { total, f in (f as? URL).map { $0.hasDirectoryPath ? total : total + bytes($0) } ?? total }
    }

    static func make(_ id: String, _ urls: [URL]) -> CacheItem {
        let existing = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        return CacheItem(id: id, bytes: existing.reduce(0) { $0 + size(of: $1) }, paths: existing.map(\.path))
    }

    /// Tudo o que existe, separado entre este catálogo e os outros.
    public static func all(catalog: String?) -> [CacheItem] {
        let mine = FeatureCache.url(catalog: catalog).lastPathComponent   // o mesmo nome nas três pastas
        let others = ["medidas", "propagadas", "as-shot"].flatMap { name -> [URL] in
            let dir = AuriPaths.supportDirectory.appendingPathComponent(name, isDirectory: true)
            return ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
                .filter { !$0.lastPathComponent.hasPrefix(".") && $0.lastPathComponent != mine }
        }
        var items = [CacheItem]()
        if catalog != nil {
            items.append(make("medidas", [FeatureCache.url(catalog: catalog)]))
            items.append(make("propagadas", [PropagatedRecord.url(catalog: catalog)]))
            if let r = RunLog.folder(catalog: catalog) { items.append(make("registros", [r])) }
        }
        items.append(make("asShot", [AuriPaths.asShot(catalog: catalog), AuriPaths.oldAsShot]))
        items.append(make("outros", others))
        items.append(make("historico", [AuriPaths.history]))
        return items
    }

    /// Manda os arquivos para o Lixo (dá para recuperar). Devolve quantos itens foram.
    /// keep = caminhos das âncoras azuis: as medidas e o As Shot delas ficam, porque uma foto já
    /// editada não pode ser medida de novo. Uma cópia do arquivo inteiro vai para o Lixo antes.
    @discardableResult
    public static func clear(ids: [String], catalog: String?, keep: Set<String> = []) -> Int {
        var n = 0
        // Tira o arquivo e grava de volta só as âncoras. false = não sobrou nada para guardar.
        func trim<T: Encodable>(_ url: URL, _ kept: T, isEmpty: Bool) -> Bool {
            !isEmpty && (try? trash(url)) != nil && (try? Store.save(kept, to: url)) != nil
        }
        for item in all(catalog: catalog) where ids.contains(item.id) {
            for p in item.paths {
                let url = URL(fileURLWithPath: p)
                var kept = false
                if item.id == "medidas", var c = Store.load(FeatureCache.self, from: url) {
                    c.entries = c.entries.filter { keep.contains($0.key) }
                    kept = trim(url, c, isEmpty: c.entries.isEmpty)
                } else if item.id == "asShot", var c = Store.load(AsShotCache.self, from: url) {
                    c.entries = c.entries.filter { keep.contains($0.key) }
                    kept = trim(url, c, isEmpty: c.entries.isEmpty)
                }
                if kept || (try? trash(url)) != nil { n += 1 }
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
    /// Catálogo aberto (para o Limpar cache saber o que é deste projeto).
    public var catalog: String?
    /// Itens do cache para mandar para o Lixo.
    public var clearCache: [String] = []
    /// Caminhos das âncoras azuis: as medidas e o As Shot delas ficam ao limpar o cache.
    public var keepPaths: [String] = []

    enum CodingKeys: String, CodingKey { case cameras, add, restore, catalog, clearCache, keepPaths }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cameras = (try? c.decodeIfPresent([Camera].self, forKey: .cameras)) ?? []
        add = (try? c.decodeIfPresent([String].self, forKey: .add)) ?? []
        restore = (try? c.decodeIfPresent([String].self, forKey: .restore)) ?? []
        catalog = (try? c.decodeIfPresent(String.self, forKey: .catalog)) ?? nil
        clearCache = ((try? c.decodeIfPresent([String].self, forKey: .clearCache)) ?? nil) ?? []
        keepPaths = ((try? c.decodeIfPresent([String].self, forKey: .keepPaths)) ?? nil) ?? []
    }

    /// Aplica na biblioteca. Mudança nos valores guarda a versão anterior no histórico da câmera.
    public func apply(to lib: inout CameraLibrary, date: String) {
        for m in add where !m.isEmpty && lib.calibration(for: m) == nil {
            lib.cameras.append(CameraCalibration(model: m, notes: "Adicionada pelo plugin", updated: date))
        }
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
