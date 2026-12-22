import Foundation

/// Registro de cada rodada, numa pasta ao lado do catálogo ("<catálogo> Auri Edits/registros").
/// Guarda o trabalho e a resposta do motor das últimas rodadas, para conferir depois.
public enum RunLog {
    public static let keep = 10

    public static func folder(catalog: String?) -> URL? {
        guard let c = catalog, !c.isEmpty else { return nil }
        let url = URL(fileURLWithPath: c)
        let name = url.deletingPathExtension().lastPathComponent
        return url.deletingLastPathComponent()
            .appendingPathComponent("\(name) Auri Edits", isDirectory: true)
            .appendingPathComponent("registros", isDirectory: true)
    }

    public static func save(command: String, catalog: String?, files: [(String, String)]) {
        guard let base = folder(catalog: catalog) else { return }
        let fm = FileManager.default
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let dir = base.appendingPathComponent("\(stamp) \(command)", isDirectory: true)
        guard (try? fm.createDirectory(at: dir, withIntermediateDirectories: true)) != nil else { return }
        for (src, name) in files where fm.fileExists(atPath: src) {
            try? fm.copyItem(at: URL(fileURLWithPath: src), to: dir.appendingPathComponent(name))
        }
        // Mantém só as últimas rodadas.
        let all = ((try? fm.contentsOfDirectory(atPath: base.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
        for old in all.dropLast(keep) { try? fm.removeItem(at: base.appendingPathComponent(old)) }
    }
}

/// O que o plugin aplicou em cada foto na última propagação (chave = caminho do RAW).
/// Serve para avisar quando uma foto propagada vira âncora sem que a curva herdada seja mexida.
public struct PropagatedRecord: Codable {
    public struct Entry: Codable {
        public var anchorName: String
        public var tone: [String: JSONValue]
        /// Como a foto estava antes: se a propagação for cancelada no meio, ela ainda está assim.
        public var before: [String: JSONValue]?
        public init(anchorName: String, tone: [String: JSONValue], before: [String: JSONValue]? = nil) {
            self.anchorName = anchorName; self.tone = tone; self.before = before
        }
    }
    public var entries: [String: Entry] = [:]
    public init() {}

    /// Ajustes comparados para saber se a foto foi corrigida à mão. Mesma lista de Comum.CHAVES_EDICAO (plugin).
    public static let keys = ["ToneCurvePV2012", "ToneCurvePV2012Red", "ToneCurvePV2012Green", "ToneCurvePV2012Blue",
                              "Shadows2012", "Highlights2012", "Blacks2012", "Whites2012", "Contrast2012",
                              "Exposure2012", "Temperature", "Tint", "Texture", "Clarity2012", "Dehaze", "Vibrance", "Saturation",
                              "Sharpness", "LuminanceSmoothing", "ColorNoiseReduction", "GrainAmount", "PostCropVignetteAmount",
                              "ParametricShadows", "ParametricDarks", "ParametricLights", "ParametricHighlights",
                              "SplitToningShadowHue", "SplitToningShadowSaturation", "SplitToningHighlightHue", "SplitToningHighlightSaturation",
                              "SplitToningBalance", "ColorGradeBlending", "ColorGradeMidtoneHue", "ColorGradeMidtoneSat", "ColorGradeGlobalHue",
                              "ColorGradeGlobalSat", "ColorGradeShadowLum", "ColorGradeMidtoneLum", "ColorGradeHighlightLum", "ColorGradeGlobalLum"]
        + ["Hue", "Saturation", "Luminance"].flatMap { kind in
            ["Red", "Orange", "Yellow", "Green", "Aqua", "Blue", "Purple", "Magenta"].map { "\(kind)Adjustment\($0)" }
        }

    public static func url(catalog: String?) -> URL {
        let cache = FeatureCache.url(catalog: catalog)
        return AuriPaths.supportDirectory.appendingPathComponent("propagadas", isDirectory: true)
            .appendingPathComponent(cache.lastPathComponent)
    }

    public static func tone(of s: DevelopSettings) -> [String: JSONValue] {
        var out = [String: JSONValue]()
        for k in keys { if let v = s[k] { out[k] = v } }
        return out
    }

    /// A foto está com estes valores? Compara só o que existe dos dois lados, com folga de arredondamento.
    static func matches(_ values: [String: JSONValue], _ now: DevelopSettings) -> Bool {
        func close(_ a: JSONValue, _ b: JSONValue, _ tol: Double) -> Bool {
            if case .array(let x) = a, case .array(let y) = b { return x.count == y.count && zip(x, y).allSatisfy { close($0, $1, tol) } }
            guard let x = a.number, let y = b.number else { return a == b }
            return abs(x - y) <= tol
        }
        return values.allSatisfy { k, v in
            guard let n = now[k] else { return true }
            return close(v, n, k == "Exposure2012" ? 0.011 : (k == "Temperature" ? 5 : 0.5))
        }
    }

    /// Foto corrigida à mão: mexida depois de propagada, ou editada sem nunca ter passado pelo Propagar
    /// (sem registro e com o balanço de branco mudado). Foto redefinida (As Shot, exposição 0) não conta.
    public func isManual(_ p: JobPhoto) -> Bool {
        guard !p.isAnchor, let path = p.path, let now = p.settings else { return false }
        if p.isAsShot && (now["Exposure2012"]?.number ?? 0) == 0 { return false }
        guard let e = entries[path] else { return p.whiteBalance != nil && !p.isAsShot }
        // Sem temperatura no "antes" = estava em As Shot; se não está mais, alguém mexeu.
        let untouched = e.before.map { ($0["Temperature"] != nil || p.isAsShot) && PropagatedRecord.matches($0, now) } ?? false
        return !PropagatedRecord.matches(e.tone, now) && !untouched
    }

    static func isIdentityCurve(_ v: JSONValue?) -> Bool {
        guard case .array(let a)? = v else { return true }
        let n = a.compactMap { $0.number }
        return n.isEmpty || n == [0, 0, 255, 255]
    }

    /// Âncoras que ainda têm a curva que o plugin copiou de outra âncora.
    public func inheritedCurves(anchors: [JobPhoto]) -> [String] {
        var out = [String]()
        for a in anchors {
            guard let path = a.path, let e = entries[path], let s = a.settings else { continue }
            let rec = e.tone["ToneCurvePV2012"]
            guard !PropagatedRecord.isIdentityCurve(rec), s["ToneCurvePV2012"] == rec else { continue }
            out.append("\(a.displayName) (curva veio da \(e.anchorName))")
        }
        return out.sorted()
    }
}

/// Resumo de uma propagação, guardado em Application Support/Auri Edits/history.
public struct HistoryEntry: Codable {
    public var date: String
    public var catalog: String?
    public var stats: JobStats
    public var cameras: [CameraCount]
    public var warnings: [String]
    public var errors: Int
    public init(date: String, catalog: String?, stats: JobStats, cameras: [CameraCount], warnings: [String], errors: Int) {
        self.date = date; self.catalog = catalog; self.stats = stats; self.cameras = cameras; self.warnings = warnings; self.errors = errors
    }

    enum CodingKeys: String, CodingKey { case date, catalog, stats, cameras, warnings, errors }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decode(String.self, forKey: .date)
        catalog = try c.decodeIfPresent(String.self, forKey: .catalog)
        stats = (try? c.decode(JobStats.self, forKey: .stats)) ?? JobStats()
        cameras = (try? c.decode([CameraCount].self, forKey: .cameras)) ?? []
        warnings = (try? c.decode([String].self, forKey: .warnings)) ?? []
        errors = (try? c.decode(Int.self, forKey: .errors)) ?? 0
    }

    public static func loadAll(folder: URL = AuriPaths.history) -> [HistoryEntry] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { Store.load(HistoryEntry.self, from: $0) }
            .sorted { $0.date > $1.date }
    }
}
