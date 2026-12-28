import Foundation

/// Lê dados de captura e medidas de uma foto (no Mac, a partir do arquivo RAW).
public typealias PhotoAnalyzer = (JobPhoto) throws -> (PhotoMeta, Features)

/// Balanço de branco "As Shot" visto pelo Lightroom, guardado entre execuções
/// (depois da primeira rodada as fotos já não estão mais em As Shot).
public struct AsShotCache: Codable {
    public struct Entry: Codable {
        public var temperature: Double; public var tint: Double; public var model: String
        /// true = lido da prévia no Preparar. Só serve para converter entre câmeras: entre fotos da mesma
        /// câmera ele traria de volta os pulos do balanço automático.
        public var preview: Bool?
        public init(temperature: Double, tint: Double, model: String, preview: Bool? = nil) {
            self.temperature = temperature; self.tint = tint; self.model = model; self.preview = preview
        }
    }
    public var entries: [String: Entry] = [:]
    public init() {}
}

struct Analyzed {
    let photo: JobPhoto
    let meta: PhotoMeta
    let features: Features
    let sqrtHist: [Double]
    /// Corpo da câmera: modelo + número de série (quando houver).
    var body: String { Analyzed.body(meta.model, photo.cameraSerial) }
    static func body(_ model: String, _ serial: String?) -> String { (serial ?? "").isEmpty ? model : model + " #" + serial! }
}

public final class Propagator {
    public let settings: EngineSettings
    public let library: CameraLibrary
    public var asShot: AsShotCache
    var asShotTimeline = [String: [(Double, Double, Double)]]()

    public init(settings: EngineSettings, library: CameraLibrary, asShot: AsShotCache = AsShotCache()) {
        self.settings = settings; self.library = library; self.asShot = asShot
    }

    // MARK: - Distância entre fotos

    /// Quanto a âncora mais próxima no tempo pode ser menos parecida e ainda ganhar (medido no projeto teste:
    /// cobre a EOSR1474, que ficava 0,55 atrás).
    static let sequenceMargin = 0.75
    /// Distância máxima até a foto anterior e a seguinte para a regra das vizinhas.
    static let neighborSeconds = 30.0
    /// Brancos abaixo disto (log2 do brilho do topo do histograma) não estão estourados.
    static let whitesClipped = -0.03
    /// Topo do histograma abaixo disto: a foto não tem brancos (escura), a regra não vale.
    static let whitesMissing = -0.5

    func distance(_ t: Analyzed, _ a: Analyzed, useTime: Bool = true) -> Double {
        let s = settings
        let minutes = useTime ? abs(t.meta.time - a.meta.time) / 60 : 0
        var dh = 0.0
        for i in 0..<min(t.sqrtHist.count, a.sqrtHist.count) { let d = t.sqrtHist[i] - a.sqrtHist[i]; dh += d * d }
        dh = dh.squareRoot()
        let dc = abs(t.features.rb - a.features.rb) + abs(t.features.gm - a.features.gm)
        let dl = abs(t.features.logmean - a.features.logmean)
        let flash = t.meta.flashFired != a.meta.flashFired
        return s.minuteWeight * min(minutes, s.maxMinutes) + s.histogramWeight * dh + s.colorWeight * dc
            + s.brightnessWeight * dl + (flash ? s.flashPenalty : 0)
    }

    func confidence(_ score: Double, _ s: EngineSettings) -> Confidence {
        score < s.highConfidenceBelow ? .alta : (score < s.mediumConfidenceBelow ? .media : .baixa)
    }

    // MARK: - Execução

    public func run(job: Job, analyze: PhotoAnalyzer) -> JobResult {
        let start = Date()
        var result = JobResult()
        var s = settings
        if let v = job.options?.adjustExposure { s.adjustExposure = v }
        if let v = job.options?.applyCameraCalibration { s.applyCameraCalibration = v }
        // `s` só vale para o resultado de cada foto; a escolha da âncora continua com `settings`.
        if let v = job.options?.exposureStrength { s.exposureBase *= v; s.exposureSameScene *= v }
        if let v = job.options?.reviewBelow { s.highConfidenceBelow = v }

        // 1. Mede todas as fotos (em paralelo).
        let photos = job.photos
        var slots = [Result<Analyzed, Error>?](repeating: nil, count: photos.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: photos.count) { i in
            let p = photos[i]
            let r: Result<Analyzed, Error>
            do {
                let (m0, f) = (p.meta != nil && p.features != nil) ? (p.meta!, p.features!) : try analyze(p)
                let m = p.adjusted(m0)
                r = .success(Analyzed(photo: p, meta: m, features: f, sqrtHist: f.hist.map { $0.squareRoot() }))
            } catch { r = .failure(error) }
            lock.lock(); slots[i] = r; lock.unlock()
        }
        var all = [Analyzed]()
        for (i, slot) in slots.enumerated() {
            switch slot {
            case .success(let a)?: all.append(a)
            case .failure(let e)?:
                result.errors.append(PhotoError(id: photos[i].id, name: photos[i].displayName, message: "\(e)"))
            case nil: break
            }
        }

        // 2. Atualiza o As Shot conhecido.
        for a in all where a.photo.isAsShot {
            if let t = a.photo.temperature, let ti = a.photo.tint {
                asShot.entries[cacheKey(a.photo)] = .init(temperature: t, tint: ti, model: a.meta.model)
            }
        }

        // 3. Âncoras coloridas.
        let anchorsAll = all.filter { $0.photo.isAnchor && $0.photo.settings != nil }
        let anchors = anchorsAll.filter { !$0.photo.isBlackAndWhite }
        let targets = all.filter { !$0.photo.isAnchor }
        result.stats.anchors = anchors.count
        result.stats.blackAndWhiteAnchors = anchorsAll.count - anchors.count
        result.stats.targets = targets.count

        // Câmeras
        var camCount = [String: (Int, Int)]()
        for a in all { var c = camCount[a.meta.model] ?? (0, 0); c.0 += 1; if a.photo.isAnchor { c.1 += 1 }; camCount[a.meta.model] = c }
        result.cameras = camCount.keys.sorted().map { m in
            CameraCount(model: m, photos: camCount[m]!.0, anchors: camCount[m]!.1, inLibrary: library.calibration(for: m) != nil)
        }
        for c in result.cameras where !c.inLibrary {
            result.warnings.append(tr("Câmera fora da biblioteca: \(c.model) (\(plural(c.photos, "foto", "fotos"))). Ela foi editada sem calibração.",
                                      "Camera not in the library: \(c.model) (\(plural(c.photos, "photo", "photos"))). It was edited without calibration."))
        }

        if anchors.isEmpty {
            result.warnings.append(anchorsAll.isEmpty ? tr("Nenhuma foto-guia pôde ser lida. Marque as fotos editadas com rótulo azul.", "No guide photo could be read. Give the edited photos the blue label.")
                                   : tr("Todas as fotos-guia estão em preto e branco. Marque de azul pelo menos uma foto colorida.", "All guide photos are black and white. Label at least one color photo blue."))
            result.attention = true
            result.stats.withoutAnchor = targets.count
            result.stats.seconds = Date().timeIntervalSince(start)
            return result
        }

        // As Shot de cada âncora: guardado, ou da foto em As Shot mais próxima no tempo da mesma câmera.
        var anchorAsShot = [String: (Double, Double)]()
        for a in anchors {
            if let e = asShot.entries[cacheKey(a.photo)], e.preview != true { anchorAsShot[a.photo.id] = (e.temperature, e.tint); continue }
            let near = all.filter { $0.meta.model == a.meta.model && $0.photo.isAsShot && $0.photo.temperature != nil && $0.photo.tint != nil }
                .min { abs($0.meta.time - a.meta.time) < abs($1.meta.time - a.meta.time) }
            if let n = near { anchorAsShot[a.photo.id] = (n.photo.temperature!, n.photo.tint!) }
        }

        // As Shot conhecido de cada câmera ao longo do dia (para fotos que já não estão em As Shot).
        asShotTimeline = [:]
        for p in all {
            let e: (Double, Double)? = p.photo.isAsShot && p.photo.temperature != nil && p.photo.tint != nil
                ? (p.photo.temperature!, p.photo.tint!)
                : asShot.entries[cacheKey(p.photo)].map { ($0.temperature, $0.tint) }
            if let e = e { asShotTimeline[p.meta.model, default: []].append((p.meta.time, e.0, e.1)) }
        }

        // 4. Para cada foto, a âncora mais parecida de qualquer câmera
        //    (âncora de outra câmera leva uma pequena penalidade). Com as cenas marcadas, só as âncoras da
        //    mesma cena concorrem; cena sem âncora usa as de outras cenas e vai para revisão.
        let lines = SceneLines(job.sceneStarts ?? [])
        func candidates(_ t: Analyzed) -> (anchors: [Analyzed], sameScene: Bool?) {
            guard let same = lines?.sameScene(t, anchors) else { return (anchors, nil) }
            return same.isEmpty ? (anchors, false) : (same, true)
        }
        var used = Set<String>()
        var out = [PhotoResult?](repeating: nil, count: targets.count)
        DispatchQueue.concurrentPerform(iterations: targets.count) { i in
            let t = targets[i]
            var best: (Double, Analyzed, Bool)?
            var nearest: (dt: Double, d: Double, a: Analyzed)?
            let (pool, sameScene) = candidates(t)
            for a in pool {
                let other = a.meta.model != t.meta.model
                let d = distance(t, a) + (other ? settings.otherCameraPenalty : 0)
                if best == nil || d < best!.0 { best = (d, a, other) }
                let dt = abs(a.meta.time - t.meta.time)
                if a.body == t.body && dt <= settings.sceneWindowSeconds && (nearest == nil || dt < nearest!.dt) { nearest = (dt, d, a) }
            }
            // Na mesma sequência, a âncora mais próxima no tempo ganha, a menos que outra seja
            // claramente mais parecida (evita fotos vizinhas pulando entre duas âncoras).
            if let n = nearest, let b = best, n.a.photo.id != b.1.photo.id,
               n.d - b.0 <= Propagator.sequenceMargin, n.d < settings.highConfidenceBelow {
                best = (n.d, n.a, false)
            }
            guard let (score, a, other) = best else { return }
            let r = buildResult(target: t, anchor: a, score: score, otherCamera: other,
                                sameScene: sameScene, anchorAsShot: anchorAsShot[a.photo.id], settings: s)
            lock.lock(); out[i] = r; lock.unlock()
        }

        // 4b. Vizinhas: foto entre duas da mesma câmera (a segundos) que usam a mesma âncora segue essa âncora
        //     (casos EOSR1457 e EOSR2388: uma medida fora do padrão não faz a foto pular de âncora).
        let anchorById = Dictionary(anchors.map { ($0.photo.id, $0) }, uniquingKeysWith: { a, _ in a })
        var used0 = [String: String]()   // id da foto → id da âncora (âncora usa ela mesma)
        for a in anchors { used0[a.photo.id] = a.photo.id }
        for r in out.compactMap({ $0 }) { used0[r.id] = r.anchorId }
        let indexById = Dictionary(targets.indices.map { (targets[$0].photo.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (_, seq) in Dictionary(grouping: all.filter { used0[$0.photo.id] != nil }, by: { $0.body }) {
            let s0 = seq.sorted { $0.meta.time < $1.meta.time }
            guard s0.count >= 3 else { continue }
            for j in 1..<(s0.count - 1) {
                let t = s0[j], p = s0[j - 1], n = s0[j + 1]
                guard !t.photo.isAnchor, let i = indexById[t.photo.id], let cur = out[i],
                      let x = used0[p.photo.id], x == used0[n.photo.id], x != cur.anchorId,
                      t.meta.time - p.meta.time <= Propagator.neighborSeconds, n.meta.time - t.meta.time <= Propagator.neighborSeconds,
                      let a = anchorById[x] else { continue }
                let (pool, sameScene) = candidates(t)
                guard pool.contains(where: { $0.photo.id == x }) else { continue }
                // A âncora das vizinhas pode ser de outra câmera: aí o balanço de branco é convertido.
                let other = a.meta.model != t.meta.model
                out[i] = buildResult(target: t, anchor: a, score: distance(t, a) + (other ? settings.otherCameraPenalty : 0),
                                     otherCamera: other, sameScene: sameScene, anchorAsShot: anchorAsShot[a.photo.id], settings: s)
            }
        }

        // 5. Âncoras recebem o painel Calibração da própria câmera (só esses ajustes).
        if s.applyCameraCalibration {
            for a in anchorsAll {
                guard let c = library.calibration(for: a.meta.model), !c.isNeutral else { continue }
                let anc = a.photo.settings ?? [:]
                var upd = DevelopSettings()
                for (k, v) in c.adjustments where v != 0 && !Propagator.isSet(anc, k) { upd[k] = .number(v) }
                if !upd.isEmpty {
                    result.anchorUpdates.append(AnchorUpdate(id: a.photo.id, name: a.photo.displayName, settings: upd))
                }
            }
            result.stats.anchorsCalibrated = result.anchorUpdates.count
        }
        for r in out {
            guard let r = r else { result.stats.withoutAnchor += 1; continue }
            result.results.append(r)
            used.insert(r.anchorId)
            switch r.confidence { case .alta: result.stats.alta += 1; case .media: result.stats.media += 1; case .baixa: result.stats.baixa += 1 }
            if r.calibrated { result.stats.calibrated += 1 }
            if r.otherCamera { result.stats.otherCamera += 1 }
            if r.otherScene { result.stats.otherScene += 1 }
        }
        let raw = result.results.filter { $0.whiteBalanceNotConverted == true }.count
        if raw > 0 {
            result.warnings.append(tr(plural(raw, "foto usou", "fotos usaram") + " foto-guia de outra câmera sem converter o balanço de branco, porque o projeto não foi preparado antes de editar (ou foi em uma versão antiga). Confira a cor.",
                                      plural(raw, "photo", "photos") + " used a guide photo from another camera without converting white balance, because the project was not prepared before editing (or was prepared in an old version). Check the color."))
            result.attention = true
        }
        result.stats.anchorsUsed = used.count
        result.stats.seconds = Date().timeIntervalSince(start)
        return result
    }

    func cacheKey(_ p: JobPhoto) -> String { p.path ?? p.id }

    /// As Shot de uma foto: o dela, o guardado, ou o da foto mais próxima no tempo da mesma câmera.
    func asShotOf(_ p: Analyzed) -> (Double, Double)? {
        if p.photo.isAsShot, let t = p.photo.temperature, let ti = p.photo.tint { return (t, ti) }
        if let e = asShot.entries[cacheKey(p.photo)] { return (e.temperature, e.tint) }
        guard let near = asShotTimeline[p.meta.model]?.min(by: { abs($0.0 - p.meta.time) < abs($1.0 - p.meta.time) }) else { return nil }
        return (near.1, near.2)
    }

    /// Este controle do painel Calibração já foi aplicado na âncora (pelo plugin ou à mão).
    /// Vale por controle: âncora só com RedHue mexido ainda precisa do RedSaturation da câmera.
    static func isSet(_ anc: DevelopSettings, _ key: String) -> Bool { (anc[key]?.number ?? 0) != 0 }

    // MARK: - Ajustes de uma foto

    func buildResult(target t: Analyzed, anchor a: Analyzed, score: Double, otherCamera: Bool,
                     sameScene: Bool?, anchorAsShot: (Double, Double)?, settings s: EngineSettings) -> PhotoResult {
        var out = SettingsFilter.globalOnly(a.photo.settings ?? [:])
        let anc = a.photo.settings ?? [:]
        let dt = abs(t.meta.time - a.meta.time)
        let near = exp(-dt / s.sceneWindowSeconds)

        // Exposição
        var dE = 0.0
        if s.adjustExposure {
            let k = s.exposureBase + s.exposureSameScene * near
            // Brancos visíveis nas duas (véu, vestido, céu sem estourar): a posição dos brancos no histograma
            // não muda quando só aparece mais branco no quadro. Ela só pode DIMINUIR a compensação do brilho
            // médio (à noite o topo do histograma são as luzes e aumentaria demais).
            var diff = a.features.logmean - t.features.logmean
            let hasWhites = { (f: Features) in f.p95 < Propagator.whitesClipped && f.p95 > Propagator.whitesMissing }
            // Só com a mesma velocidade e abertura (e ISO, quando houver): câmera igual, luz provavelmente igual.
            func same(_ x: Double?, _ y: Double?) -> Bool { guard let x, let y else { return x == nil && y == nil } ; return abs(x - y) <= 0.01 * max(x, y) }
            let sameCamera = t.meta.shutter != nil && t.meta.fNumber != nil && same(t.meta.shutter, a.meta.shutter)
                && same(t.meta.fNumber, a.meta.fNumber) && (t.meta.iso == nil || a.meta.iso == nil || same(t.meta.iso, a.meta.iso))
            if sameCamera && hasWhites(a.features) && hasWhites(t.features) {
                let w = a.features.p95 - t.features.p95
                diff = (w * diff <= 0) ? 0 : (abs(w) < abs(diff) ? w : diff)
            }
            dE = max(-s.exposureLimit, min(s.exposureLimit, k * diff))
        }
        let baseExp = anc["Exposure2012"]?.number ?? 0
        out["Exposure2012"] = .number(round2(baseExp + dE))

        // Balanço de branco: mesma câmera e mesma cena copia o da âncora
        // (sem as cenas marcadas, mesma cena = até sceneWindowSeconds).
        // Fora disso, mantém a correção que você fez na âncora em relação ao As Shot,
        // e entre cenas diferentes acompanha um pouco a cor da luz.
        // Âncora de outra câmera (v0.5.0): a correção vai relativa ao As Shot de cada câmera.
        // Nas suas âncoras do casamento teste, R8 no As Shot (5950/+5) e R no As Shot (5700/+14)
        // são o mesmo tom; então uma âncora da R em +14 vira +5 na R8, e +16 vira +7.
        let ratio = exp(-s.whiteBalanceSlope * (1 - near) * (t.features.rb - a.features.rb))
        let ancT = anc["Temperature"]?.number ?? anc["CustomTemperature"]?.number
        let ancTint = anc["Tint"]?.number ?? anc["CustomTint"]?.number
        var temp: Double?, tint: Double?
        var notConverted: Bool?
        if let aT = ancT, let aTi = ancTint {
            let tAs: (Double, Double)? = otherCamera ? asShotOf(t)
                : (t.photo.isAsShot && t.photo.temperature != nil && t.photo.tint != nil
                    ? (t.photo.temperature!, t.photo.tint!)
                    : asShot.entries[cacheKey(t.photo)].flatMap { $0.preview == true ? nil : ($0.temperature, $0.tint) })
            let aAs = otherCamera ? asShotOf(a) : anchorAsShot
            if !otherCamera && (sameScene ?? (dt <= s.sceneWindowSeconds)) {
                // Mesma câmera e mesma cena: copia o da âncora (a luz é a mesma; ignora os "pulos" do AWB).
                temp = aT
                tint = aTi
            } else if let ta = tAs, let aa = aAs {
                temp = ta.0 * (aT / aa.0) * ratio
                tint = ta.1 + (aTi - aa.1)
            } else {
                temp = aT * ratio
                tint = aTi
                if otherCamera { notConverted = true }
            }
        }

        // Painel Calibração (v0.5.0): universal. Toda foto de câmera calibrada recebe a calibração
        // da própria câmera. Se a âncora já tem a calibração da câmera dela, ela é tirada antes
        // (a base é o seu preset). Temperatura e tint não entram aqui.
        var calibrated = false
        if s.applyCameraCalibration {
            let tc = library.calibration(for: t.meta.model).flatMap { $0.isNeutral ? nil : $0 }
            let ac = library.calibration(for: a.meta.model).flatMap { $0.isNeutral ? nil : $0 }
            var adds = [String: Double]()
            if let c = ac {
                for (k, v) in c.adjustments where Propagator.isSet(anc, k) { adds[k, default: 0] -= v }
            }
            if let c = tc { for (k, v) in c.adjustments { adds[k, default: 0] += v } }
            for (k, v) in adds where v != 0 {
                out[k] = .number(max(-100, min(100, ((out[k]?.number) ?? 0) + v)))
            }
            if let c = tc, c.adjustments.values.contains(where: { $0 != 0 }) { calibrated = true }
        }
        if let tt = temp, let ti = tint {
            out["WhiteBalance"] = .string("Custom")
            out["Temperature"] = .number(max(2000, min(50000, tt.rounded())))
            out["Tint"] = .number(max(-150, min(150, ti.rounded())))
        }

        return PhotoResult(id: t.photo.id, name: t.photo.displayName, anchorId: a.photo.id, anchorName: a.photo.displayName,
                           confidence: sameScene == false && confidence(score, s) == .alta ? .media : confidence(score, s), score: round2(score), exposureDelta: round2(dE * 1000) / 1000,
                           calibrated: calibrated, otherCamera: otherCamera, otherScene: sameScene == false,
                           whiteBalanceNotConverted: notConverted, settings: out)
    }
}

/// "1 foto", "3 fotos".
/// Texto que a pessoa lê, no idioma que o plugin manda em AURI_LANG (sem ela, português).
public func tr(_ pt: String, _ en: String) -> String { ProcessInfo.processInfo.environment["AURI_LANG"] == "en" ? en : pt }
public func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }

func round2(_ x: Double) -> Double { (x * 100).rounded() / 100 }

/// Quais ajustes da âncora são copiados: só os globais de cor e tom.
public enum SettingsFilter {
    static let skip: NSRegularExpression = {
        let p = #"^(RawFileName|Version|CompatibleVersion|ProcessVersion|GrainSeed|HasSettings|HasCrop|Crop\w*|AlreadyApplied|.*Digest|LensProfile(Name|Filename|Setup|IsEmbedded|DistortionScale)|Upright\w*|Perspective\w*|WhiteBalance|Temperature|Tint|CustomTemperature|CustomTint|AutoWhiteVersion|Mask\w*|Correction\w*|Local\w*|pm_\w*|ToggleStyle\w*|What|Name|UUID|Copyright|Supports\w*|PresetType|Cluster|ShowIn\w*|CameraModelRestriction|ContactInfo|RequiresRGBTables|LookTable|LookName|Table_\w*|Shape\w*|Spot\w*|Source\w*|Size[XY]|Radius|Flow|Feather|Amount|Opacity|Seed|X|Y|.*Bounds\w*|.*Area\w*|Stage3\w*|ReferencePoint|Top|Left|Bottom|Right|Zero[XY]|Full[XY]|Angle|Midpoint|Roundness|Flipped|Alpha|CenterValue|PerimeterValue|Origin|Type|Invert|SampleType|LumRange|LuminanceDepthSampleInfo|RGB\w*|Lab\w*|AllowFilters|Title|FilterID|Min\w*Version|OrderIndex\w|ShouldDelete\w*|CompressedSettings|Blend\w*|Matrix\w*|Black|PixelType|Planes|fill_method|IngestInfo|CenterWeight|InputDigest\w*|ModelVersion|FullMaskSize|WholeImageArea|ErrorReason|ConvertToGrayscale|GrayMixer\w*|CurveRefineSaturation|OverrideLookVignette|HDREditMode|RetouchAreas|RetouchInfo|orientation|Orientation)$"#
        return try! NSRegularExpression(pattern: p)
    }()

    public static func isGlobal(_ key: String) -> Bool {
        skip.firstMatch(in: key, range: NSRange(key.startIndex..., in: key)) == nil
    }

    public static func globalOnly(_ s: DevelopSettings) -> DevelopSettings {
        var out = DevelopSettings()
        for (k, v) in s where isGlobal(k) {
            switch v {
            case .number, .string, .bool: out[k] = v
            case .array where v.isNumberArray: out[k] = v
            default: break
            }
        }
        return out
    }
}
