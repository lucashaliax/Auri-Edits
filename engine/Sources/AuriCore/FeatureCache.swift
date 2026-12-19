import Foundation

/// Medidas guardadas por foto (chave = caminho do arquivo original).
/// "lightroom" = medida numa renderização do Lightroom antes da edição (preferida);
/// "camera" = prévia embutida no RAW (reserva).
public struct FeatureCache: Codable {
    public struct Entry: Codable {
        public var features: Features
        public var meta: PhotoMeta?
        public var source: String
        public var date: String?
        public init(features: Features, meta: PhotoMeta?, source: String, date: String? = nil) {
            self.features = features; self.meta = meta; self.source = source; self.date = date
        }
    }
    public var version = 1
    public var entries: [String: Entry] = [:]
    public init() {}

    /// Um arquivo por catálogo.
    public static func url(catalog: String?) -> URL {
        let name = catalog.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent } ?? "sem-catalogo"
        let safe = name.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : "-" }
        var h: UInt64 = 1469598103934665603
        for b in (catalog ?? "").utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return AuriPaths.supportDirectory.appendingPathComponent("medidas", isDirectory: true)
            .appendingPathComponent("\(String(safe))-\(String(h % 1_000_000, radix: 36)).json")
    }

    public static func load(catalog: String?, extraDirs: [String] = []) -> FeatureCache {
        var cache = Store.load(FeatureCache.self, from: url(catalog: catalog)) ?? FeatureCache()
        for dir in extraDirs {
            let files = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
            for f in files where f.hasSuffix(".json") {
                guard let extra = Store.load(FeatureCache.self, from: URL(fileURLWithPath: dir).appendingPathComponent(f)) else { continue }
                for (k, v) in extra.entries where cache.entries[k] == nil { cache.entries[k] = v }
            }
        }
        return cache
    }

    public func save(catalog: String?) throws { try Store.save(self, to: FeatureCache.url(catalog: catalog)) }
}
