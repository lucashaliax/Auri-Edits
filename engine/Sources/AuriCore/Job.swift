import Foundation

/// Uma foto enviada pelo plugin.
public struct JobPhoto: Codable {
    /// Identificador da foto no catálogo (localIdentifier).
    public var id: String
    public var path: String?
    public var name: String?
    /// Rótulo azul.
    public var isAnchor: Bool
    /// Ajustes de revelação atuais (âncoras: todos; outras fotos: só os de PropagatedRecord.keys).
    public var settings: DevelopSettings?
    /// Balanço de branco atual: "As Shot", "Custom"...
    public var whiteBalance: String?
    public var temperature: Double?
    public var tint: Double?
    /// Opcional: dados já medidos (testes e reprocessamento).
    public var meta: PhotoMeta?
    public var features: Features?
    /// Renderização JPEG feita pelo Lightroom (passo Preparar).
    public var renderPath: String?
    /// Horário de captura como o Lightroom mostra (segundos desde 2001), já com
    /// correções de relógio feitas no catálogo. Tem prioridade sobre o EXIF do arquivo.
    public var captureTime: Double?
    /// Modelo da câmera como o Lightroom mostra.
    public var cameraModel: String?
    /// Número de série do corpo (separa duas câmeras do mesmo modelo nas cenas).
    public var cameraSerial: String?

    public init(id: String, path: String? = nil, name: String? = nil, isAnchor: Bool, settings: DevelopSettings? = nil,
                whiteBalance: String? = nil, temperature: Double? = nil, tint: Double? = nil,
                meta: PhotoMeta? = nil, features: Features? = nil) {
        self.id = id; self.path = path; self.name = name; self.isAnchor = isAnchor; self.settings = settings
        self.whiteBalance = whiteBalance; self.temperature = temperature; self.tint = tint; self.meta = meta; self.features = features
    }

    enum CodingKeys: String, CodingKey { case id, path, name, isAnchor, settings, whiteBalance, temperature, tint, meta, features, renderPath, captureTime, cameraModel, cameraSerial }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        path = try c.decodeIfPresent(String.self, forKey: .path)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        isAnchor = try c.decodeIfPresent(Bool.self, forKey: .isAnchor) ?? false
        // O Lua manda {} para tabela vazia; aceita objeto ou nada.
        settings = try? c.decodeIfPresent(DevelopSettings.self, forKey: .settings)
        whiteBalance = try c.decodeIfPresent(String.self, forKey: .whiteBalance)
        temperature = try c.decodeIfPresent(Double.self, forKey: .temperature)
        tint = try c.decodeIfPresent(Double.self, forKey: .tint)
        meta = try c.decodeIfPresent(PhotoMeta.self, forKey: .meta)
        features = try c.decodeIfPresent(Features.self, forKey: .features)
        renderPath = try c.decodeIfPresent(String.self, forKey: .renderPath)
        captureTime = try c.decodeIfPresent(Double.self, forKey: .captureTime)
        cameraModel = try c.decodeIfPresent(String.self, forKey: .cameraModel)
        cameraSerial = try? c.decodeIfPresent(String.self, forKey: .cameraSerial)
    }

    /// Aplica horário e modelo do catálogo por cima do que veio do arquivo.
    public func adjusted(_ m: PhotoMeta) -> PhotoMeta {
        var out = m
        if let t = captureTime { out.time = t + 978_307_200 }
        if let model = cameraModel, !model.isEmpty { out.model = model }
        return out
    }

    /// Foto em preto e branco: não serve de âncora para as coloridas.
    public var isBlackAndWhite: Bool { settings?["ConvertToGrayscale"]?.bool ?? false }
    public var isAsShot: Bool { (whiteBalance ?? "").lowercased().replacingOccurrences(of: " ", with: "") == "asshot" }
    public var displayName: String { name ?? path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? id }
}

public struct JobOptions: Codable {
    public var adjustExposure: Bool?
    public var applyCameraCalibration: Bool?
    /// Não mexe nas fotos corrigidas à mão depois da última propagação.
    public var keepManualEdits: Bool?
    /// Sensibilidade da divisão em cenas, 1 (menos cenas) a 5 (mais cenas).
    public var sceneSensitivity: Int?
    /// Força da compensação de brilho desta rodada (1 = a dos ajustes do motor).
    public var exposureStrength: Double?
    /// Nota abaixo da qual a foto não vai para a revisão. Não muda a escolha da âncora
    /// (essa usa highConfidenceBelow). nil = highConfidenceBelow.
    public var reviewBelow: Double?
    public init(adjustExposure: Bool? = nil, applyCameraCalibration: Bool? = nil) {
        self.adjustExposure = adjustExposure; self.applyCameraCalibration = applyCameraCalibration
    }
}

public struct Job: Codable {
    public var version: Int
    public var catalog: String?
    public var options: JobOptions?
    public var photos: [JobPhoto]
    /// Primeira foto de cada cena do projeto (podem não estar em `photos`). Sem isto, o Propagar não separa cenas.
    public var sceneStarts: [JobPhoto]?
    public init(version: Int = 1, catalog: String? = nil, options: JobOptions? = nil, photos: [JobPhoto], sceneStarts: [JobPhoto]? = nil) {
        self.version = version; self.catalog = catalog; self.options = options; self.photos = photos; self.sceneStarts = sceneStarts
    }
}

public enum Confidence: String, Codable { case alta, media, baixa }

public struct PhotoResult: Codable {
    public var id: String
    public var name: String
    public var anchorId: String
    public var anchorName: String
    public var confidence: Confidence
    public var score: Double
    public var exposureDelta: Double
    public var calibrated: Bool
    public var otherCamera: Bool
    /// A cena da foto não tem âncora: usou a de outra cena.
    public var otherScene: Bool
    /// true = âncora de outra câmera, mas sem o As Shot das duas: o balanço de branco foi copiado sem converter.
    public var whiteBalanceNotConverted: Bool?
    public var settings: DevelopSettings
}

public struct PhotoError: Codable {
    public var id: String
    public var name: String
    public var message: String
    public init(id: String, name: String, message: String) { self.id = id; self.name = name; self.message = message }
}

public struct CameraCount: Codable {
    public var model: String
    public var photos: Int
    public var anchors: Int
    public var inLibrary: Bool
}

public struct JobStats: Codable {
    public var targets = 0
    public var anchors = 0
    public var anchorsUsed = 0
    public var blackAndWhiteAnchors = 0
    public var alta = 0
    public var media = 0
    public var baixa = 0
    public var withoutAnchor = 0
    public var calibrated = 0
    /// Fotos que copiaram âncora de outra câmera (com balanço de branco compensado).
    public var otherCamera = 0
    /// Fotos de cenas sem âncora, que copiaram âncora de outra cena.
    public var otherScene = 0
    /// Âncoras que receberam o painel Calibração da própria câmera nesta rodada.
    public var anchorsCalibrated = 0
    /// Fotos medidas pela renderização do Lightroom / pela prévia da câmera.
    public var measuredByLightroom = 0
    public var measuredByCamera = 0
    public var seconds = 0.0
    public init() {}

    enum CodingKeys: String, CodingKey { case targets, anchors, anchorsUsed, blackAndWhiteAnchors, alta, media, baixa, withoutAnchor, calibrated, otherCamera, otherScene, anchorsCalibrated, measuredByLightroom, measuredByCamera, seconds }
    // Histórico de versões antigas pode não ter todos os campos.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func i(_ k: CodingKeys) -> Int { ((try? c.decodeIfPresent(Int.self, forKey: k)) ?? nil) ?? 0 }
        targets = i(.targets); anchors = i(.anchors); anchorsUsed = i(.anchorsUsed); blackAndWhiteAnchors = i(.blackAndWhiteAnchors)
        alta = i(.alta); media = i(.media); baixa = i(.baixa); withoutAnchor = i(.withoutAnchor); calibrated = i(.calibrated)
        otherCamera = i(.otherCamera); otherScene = i(.otherScene); anchorsCalibrated = i(.anchorsCalibrated)
        measuredByLightroom = i(.measuredByLightroom); measuredByCamera = i(.measuredByCamera)
        seconds = ((try? c.decodeIfPresent(Double.self, forKey: .seconds)) ?? nil) ?? 0
    }
}

public struct AnchorUpdate: Codable {
    public var id: String
    public var name: String
    public var settings: DevelopSettings
}

public struct JobResult: Codable {
    public var version = 1
    public var engineVersion = AuriEngine.version
    public var results: [PhotoResult] = []
    /// Só o painel Calibração a gravar nas âncoras (o resto da âncora não muda).
    public var anchorUpdates: [AnchorUpdate] = []
    /// Fotos corrigidas à mão que ficaram como estavam.
    public var kept: [String] = []
    public var errors: [PhotoError] = []
    public var cameras: [CameraCount] = []
    public var warnings: [String] = []
    /// Algum aviso é importante: o plugin mostra o resumo mesmo quando deu tudo certo.
    public var attention = false
    public var stats = JobStats()
}

public enum AuriEngine {
    public static let version = "1.1.0"
}
