import Foundation

/// Calibração de uma câmera em relação à câmera de referência.
public struct CameraCalibration: Codable, Equatable {
    public var model: String
    /// Câmera de referência: não recebe correção.
    public var isReference: Bool
    /// Multiplica a temperatura (ex.: 0,97 = 3% mais fria).
    public var temperatureScale: Double
    /// Soma no tint.
    public var tintOffset: Double
    /// Soma em ajustes do painel Calibração (RedHue, RedSaturation...).
    public var adjustments: [String: Double]
    public var enabled: Bool
    public var notes: String
    public var updated: String
    /// Versões anteriores (a mais recente por último), para voltar atrás.
    public var history: [CalibrationVersion]

    public init(model: String, isReference: Bool = false, temperatureScale: Double = 1, tintOffset: Double = 0,
                adjustments: [String: Double] = [:], enabled: Bool = true, notes: String = "", updated: String = "",
                history: [CalibrationVersion] = []) {
        self.model = model; self.isReference = isReference; self.temperatureScale = temperatureScale
        self.tintOffset = tintOffset; self.adjustments = adjustments; self.enabled = enabled; self.notes = notes; self.updated = updated
        self.history = history
    }

    enum CodingKeys: String, CodingKey { case model, isReference, temperatureScale, tintOffset, adjustments, enabled, notes, updated, history }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        model = try c.decode(String.self, forKey: .model)
        isReference = try c.decodeIfPresent(Bool.self, forKey: .isReference) ?? false
        temperatureScale = try c.decodeIfPresent(Double.self, forKey: .temperatureScale) ?? 1
        tintOffset = try c.decodeIfPresent(Double.self, forKey: .tintOffset) ?? 0
        adjustments = try c.decodeIfPresent([String: Double].self, forKey: .adjustments) ?? [:]
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        updated = try c.decodeIfPresent(String.self, forKey: .updated) ?? ""
        history = (try? c.decodeIfPresent([CalibrationVersion].self, forKey: .history)) ?? []
    }

    /// Só os valores de correção, sem nome nem notas.
    public var values: CalibrationValues {
        get { CalibrationValues(temperatureScale: temperatureScale, tintOffset: tintOffset, adjustments: adjustments) }
        set { temperatureScale = newValue.temperatureScale; tintOffset = newValue.tintOffset; adjustments = newValue.adjustments }
    }

    /// Guarda a versão atual no histórico e troca pelos valores novos.
    public mutating func replaceValues(with v: CalibrationValues, notes newNotes: String, date: String) {
        history.append(CalibrationVersion(values: values, notes: notes, date: updated))
        if history.count > 20 { history.removeFirst(history.count - 20) }
        values = v; notes = newNotes; updated = date
    }

    public var isNeutral: Bool { isReference || !enabled || (temperatureScale == 1 && tintOffset == 0 && adjustments.values.allSatisfy { $0 == 0 }) }
}

/// Os números de uma calibração: temperatura, tint e painel Calibração do Lightroom.
public struct CalibrationValues: Codable, Equatable {
    public var temperatureScale: Double
    public var tintOffset: Double
    public var adjustments: [String: Double]
    public init(temperatureScale: Double = 1, tintOffset: Double = 0, adjustments: [String: Double] = [:]) {
        self.temperatureScale = temperatureScale; self.tintOffset = tintOffset; self.adjustments = adjustments
    }
    enum CodingKeys: String, CodingKey { case temperatureScale, tintOffset, adjustments }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        temperatureScale = try c.decodeIfPresent(Double.self, forKey: .temperatureScale) ?? 1
        tintOffset = try c.decodeIfPresent(Double.self, forKey: .tintOffset) ?? 0
        // O Lua grava tabela vazia como []; aceita objeto ou nada.
        adjustments = (try? c.decodeIfPresent([String: Double].self, forKey: .adjustments)) ?? [:]
    }
    public static let zero = CalibrationValues()
    public func adjustment(_ key: String) -> Double { adjustments[key] ?? 0 }
    public var isZero: Bool { temperatureScale == 1 && tintOffset == 0 && adjustments.values.allSatisfy { $0 == 0 } }

    /// Ajustes do painel Calibração do Lightroom, na ordem do painel.
    public static let panelKeys = ["ShadowTint", "RedHue", "RedSaturation", "GreenHue", "GreenSaturation", "BlueHue", "BlueSaturation"]
}

public struct CalibrationVersion: Codable, Equatable {
    public var values: CalibrationValues
    public var notes: String
    public var date: String
    public init(values: CalibrationValues, notes: String, date: String) { self.values = values; self.notes = notes; self.date = date }
}

public struct CameraLibrary: Codable, Equatable {
    public var version: Int = 1
    public var cameras: [CameraCalibration]

    public init(cameras: [CameraCalibration]) { self.cameras = cameras }

    /// Busca pelo nome exato do modelo (um "Canon EOS R" nunca pega a "Canon EOS R8").
    public func calibration(for model: String) -> CameraCalibration? {
        cameras.first { $0.model == model }
    }

    public var referenceModel: String? { cameras.first { $0.isReference }?.model }

    /// Valores aprovados no casamento teste (dez/2026).
    public static let defaults = CameraLibrary(cameras: [
        CameraCalibration(model: "Canon EOS R", isReference: true, notes: "Câmera de referência", updated: "2026-12-18"),
        CameraCalibration(model: "Canon EOS R8", temperatureScale: 0.97, tintOffset: -7,
                          adjustments: ["RedHue": 2, "RedSaturation": -3],
                          notes: "Pares EOSR0896/IMG_7458 e EOSR0915/IMG_7495", updated: "2026-12-18"),
        CameraCalibration(model: "Canon EOS 6D", temperatureScale: 1.04, tintOffset: -3,
                          adjustments: ["RedHue": 5, "RedSaturation": -8],
                          notes: "v3, pares EOSR1242/IMG_0113, EOSR0935/IMG_0087, EOSR0971/IMG_0092", updated: "2026-12-18"),
    ])
}

/// Parâmetros do motor. Os padrões vêm do casamento teste.
public struct EngineSettings: Codable, Equatable {
    /// Sobe quando os padrões mudam; arquivos antigos são trocados pelos padrões novos.
    public static let currentVersion = 3
    public var version = EngineSettings.currentVersion
    // Distância entre fotos (quanto menor, mais parecidas)
    public var minuteWeight = 0.15
    public var maxMinutes = 60.0
    public var histogramWeight = 3.0
    public var colorWeight = 2.0
    public var brightnessWeight = 0.3
    public var flashPenalty = 2.0
    /// Âncora de outra câmera só entra se não houver da mesma, e com esta penalidade.
    public var otherCameraPenalty = 3.0

    // Confiança
    public var highConfidenceBelow = 2.0
    public var mediumConfidenceBelow = 5.0

    // Exposição: dE = k·(brilho âncora − brilho foto), k = base + mesmaCena·exp(−Δt/janela).
    // Calibrado nas renderizações do Lightroom (passo Analisar).
    public var adjustExposure = true
    public var exposureBase = 0.12
    public var exposureSameScene = 0.55
    public var sceneWindowSeconds = 600.0
    public var exposureLimit = 1.0

    // Balanço de branco entre cenas
    public var whiteBalanceSlope = 0.11

    public var applyCameraCalibration = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = EngineSettings.base
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        minuteWeight = try c.decodeIfPresent(type(of: d.minuteWeight), forKey: .minuteWeight) ?? d.minuteWeight
        maxMinutes = try c.decodeIfPresent(type(of: d.maxMinutes), forKey: .maxMinutes) ?? d.maxMinutes
        histogramWeight = try c.decodeIfPresent(type(of: d.histogramWeight), forKey: .histogramWeight) ?? d.histogramWeight
        colorWeight = try c.decodeIfPresent(type(of: d.colorWeight), forKey: .colorWeight) ?? d.colorWeight
        brightnessWeight = try c.decodeIfPresent(type(of: d.brightnessWeight), forKey: .brightnessWeight) ?? d.brightnessWeight
        flashPenalty = try c.decodeIfPresent(type(of: d.flashPenalty), forKey: .flashPenalty) ?? d.flashPenalty
        otherCameraPenalty = try c.decodeIfPresent(type(of: d.otherCameraPenalty), forKey: .otherCameraPenalty) ?? d.otherCameraPenalty
        highConfidenceBelow = try c.decodeIfPresent(type(of: d.highConfidenceBelow), forKey: .highConfidenceBelow) ?? d.highConfidenceBelow
        mediumConfidenceBelow = try c.decodeIfPresent(type(of: d.mediumConfidenceBelow), forKey: .mediumConfidenceBelow) ?? d.mediumConfidenceBelow
        adjustExposure = try c.decodeIfPresent(type(of: d.adjustExposure), forKey: .adjustExposure) ?? d.adjustExposure
        exposureBase = try c.decodeIfPresent(type(of: d.exposureBase), forKey: .exposureBase) ?? d.exposureBase
        exposureSameScene = try c.decodeIfPresent(type(of: d.exposureSameScene), forKey: .exposureSameScene) ?? d.exposureSameScene
        sceneWindowSeconds = try c.decodeIfPresent(type(of: d.sceneWindowSeconds), forKey: .sceneWindowSeconds) ?? d.sceneWindowSeconds
        exposureLimit = try c.decodeIfPresent(type(of: d.exposureLimit), forKey: .exposureLimit) ?? d.exposureLimit
        whiteBalanceSlope = try c.decodeIfPresent(type(of: d.whiteBalanceSlope), forKey: .whiteBalanceSlope) ?? d.whiteBalanceSlope
        applyCameraCalibration = try c.decodeIfPresent(type(of: d.applyCameraCalibration), forKey: .applyCameraCalibration) ?? d.applyCameraCalibration
    }
    private static let base = EngineSettings()
    enum CodingKeys: String, CodingKey { case version, minuteWeight, maxMinutes, histogramWeight, colorWeight, brightnessWeight, flashPenalty, otherCameraPenalty, highConfidenceBelow, mediumConfidenceBelow, adjustExposure, exposureBase, exposureSameScene, sceneWindowSeconds, exposureLimit, whiteBalanceSlope, applyCameraCalibration }
}

/// Onde ficam os dados compartilhados entre plugin e app.
public enum AuriPaths {
    public static var supportDirectory: URL {
        if let custom = ProcessInfo.processInfo.environment["AURI_SUPPORT_DIR"] {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Auri Edits", isDirectory: true)
    }
    public static var cameras: URL { supportDirectory.appendingPathComponent("cameras.json") }
    public static var settings: URL { supportDirectory.appendingPathComponent("settings.json") }
    public static var asShotCache: URL { supportDirectory.appendingPathComponent("as-shot.json") }
    public static var history: URL { supportDirectory.appendingPathComponent("history", isDirectory: true) }
    /// Pares gerados pelo plugin para calibrar câmeras (uma pasta por modelo).
    public static var calibration: URL { supportDirectory.appendingPathComponent("calibracao", isDirectory: true) }
    public static func calibrationFolder(model: String) -> URL {
        calibration.appendingPathComponent(safeName(model), isDirectory: true)
    }
    /// Mesmo critério do plugin (Lua: gsub('[^%w]+', '-')).
    public static func safeName(_ s: String) -> String {
        var out = "", lastDash = false
        for u in s.unicodeScalars {
            let isAlnum = (u.value >= 48 && u.value <= 57) || (u.value >= 65 && u.value <= 90) || (u.value >= 97 && u.value <= 122)
            if isAlnum { out.unicodeScalars.append(u); lastDash = false }
            else if !lastDash { out += "-"; lastDash = true }
        }
        return out
    }
}

public enum Store {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e
    }()

    public static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    public static func save<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(value).write(to: url, options: .atomic)
    }

    /// Lê a biblioteca; cria com os valores padrão na primeira vez.
    public static func cameraLibrary() -> CameraLibrary {
        if let lib = load(CameraLibrary.self, from: AuriPaths.cameras) { return lib }
        try? save(CameraLibrary.defaults, to: AuriPaths.cameras)
        return .defaults
    }

    public static func saveCameraLibrary(_ lib: CameraLibrary) throws { try save(lib, to: AuriPaths.cameras) }
    public static func saveEngineSettings(_ s: EngineSettings) throws {
        var v = s; v.version = EngineSettings.currentVersion
        try save(v, to: AuriPaths.settings)
    }

    public static func engineSettings() -> EngineSettings {
        if let s = load(EngineSettings.self, from: AuriPaths.settings), s.version >= EngineSettings.currentVersion { return s }
        try? save(EngineSettings(), to: AuriPaths.settings)
        return EngineSettings()
    }
}
