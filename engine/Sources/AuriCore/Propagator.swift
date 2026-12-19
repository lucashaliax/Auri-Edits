import Foundation

/// Lê dados de captura e medidas de uma foto (no Mac, a partir do arquivo RAW).
public typealias PhotoAnalyzer = (JobPhoto) throws -> (PhotoMeta, Features)

/// Balanço de branco "As Shot" visto pelo Lightroom, guardado entre execuções
/// (depois da primeira rodada as fotos já não estão mais em As Shot).
public struct AsShotCache: Codable {
    public struct Entry: Codable { public var temperature: Double; public var tint: Double; public var model: String }
    public var entries: [String: Entry] = [:]
    public init() {}
}

struct Analyzed {
    let photo: JobPhoto
    let meta: PhotoMeta
    let features: Features
    let sqrtHist: [Double]
}

public final class Propagator {
    public let settings: EngineSettings
    public let library: CameraLibrary
    public var asShot: AsShotCache

    public init(settings: EngineSettings, library: CameraLibrary, asShot: AsShotCache = AsShotCache()) {
        self.settings = settings; self.library = library; self.asShot = asShot
    }

    // MARK: - Distância entre fotos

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

    func confidence(_ score: Double) -> Confidence {
        score < settings.highConfidenceBelow ? .alta : (score < settings.mediumConfidenceBelow ? .media : .baixa)
    }

    // MARK: - Execução

    public func run(job: Job, analyze: PhotoAnalyzer) -> JobResult {
        let start = Date()
        var result = JobResult()
        var s = settings
        if let v = job.options?.adjustExposure { s.adjustExposure = v }
        if let v = job.options?.applyCameraCalibration { s.applyCameraCalibration = v }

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
        let anchors = anchorsAll.filter { !(($0.photo.settings?["ConvertToGrayscale"]?.bool) ?? false) }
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
            result.warnings.append("Câmera fora da biblioteca: \(c.model) (\(c.photos) fotos). Ela foi editada sem calibração.")
        }

        if anchors.isEmpty {
            result.warnings.append("Nenhuma âncora encontrada. Marque as fotos editadas com rótulo azul.")
            result.stats.withoutAnchor = targets.count
            result.stats.seconds = Date().timeIntervalSince(start)
            return result
        }

        // As Shot de cada âncora: guardado, ou da foto em As Shot mais próxima no tempo da mesma câmera.
        var anchorAsShot = [String: (Double, Double)]()
        for a in anchors {
            if let e = asShot.entries[cacheKey(a.photo)] { anchorAsShot[a.photo.id] = (e.temperature, e.tint); continue }
            let near = all.filter { $0.meta.model == a.meta.model && $0.photo.isAsShot && $0.photo.temperature != nil && $0.photo.tint != nil }
                .min { abs($0.meta.time - a.meta.time) < abs($1.meta.time - a.meta.time) }
            if let n = near { anchorAsShot[a.photo.id] = (n.photo.temperature!, n.photo.tint!) }
        }

        // 4. Para cada foto, a âncora mais próxima.
        var used = Set<String>()
        let byModel = Dictionary(grouping: anchors, by: { $0.meta.model })
        var out = [PhotoResult?](repeating: nil, count: targets.count)
        DispatchQueue.concurrentPerform(iterations: targets.count) { i in
            let t = targets[i]
            var best: (Double, Analyzed, Bool)?
            for a in byModel[t.meta.model] ?? [] {
                let d = distance(t, a)
                if best == nil || d < best!.0 { best = (d, a, false) }
            }
            if best == nil {
                for a in anchors {
                    let d = distance(t, a) + settings.otherCameraPenalty
                    if best == nil || d < best!.0 { best = (d, a, true) }
                }
            }
            guard let (score, a, other) = best else { return }
            let r = buildResult(target: t, anchor: a, score: score, otherCamera: other,
                                anchorAsShot: anchorAsShot[a.photo.id], settings: s)
            lock.lock(); out[i] = r; lock.unlock()
        }
        for r in out {
            guard let r = r else { result.stats.withoutAnchor += 1; continue }
            result.results.append(r)
            used.insert(r.anchorId)
            switch r.confidence { case .alta: result.stats.alta += 1; case .media: result.stats.media += 1; case .baixa: result.stats.baixa += 1 }
            if r.calibrated { result.stats.calibrated += 1 }
        }
        result.stats.anchorsUsed = used.count
        result.stats.seconds = Date().timeIntervalSince(start)
        return result
    }

    func cacheKey(_ p: JobPhoto) -> String { p.path ?? p.id }

    // MARK: - Ajustes de uma foto

    func buildResult(target t: Analyzed, anchor a: Analyzed, score: Double, otherCamera: Bool,
                     anchorAsShot: (Double, Double)?, settings s: EngineSettings) -> PhotoResult {
        var out = SettingsFilter.globalOnly(a.photo.settings ?? [:])
        let anc = a.photo.settings ?? [:]
        let dt = abs(t.meta.time - a.meta.time)
        let near = exp(-dt / s.sceneWindowSeconds)

        // Exposição
        var dE = 0.0
        if s.adjustExposure {
            let k = s.exposureBase + s.exposureSameScene * near
            dE = max(-s.exposureLimit, min(s.exposureLimit, k * (a.features.logmean - t.features.logmean)))
        }
        let baseExp = anc["Exposure2012"]?.number ?? 0
        out["Exposure2012"] = .number(round2(baseExp + dE))

        // Balanço de branco: mantém a correção que você fez na âncora em relação ao As Shot,
        // e entre cenas diferentes acompanha um pouco a cor da luz.
        let ratio = exp(-s.whiteBalanceSlope * (1 - near) * (t.features.rb - a.features.rb))
        let ancT = anc["Temperature"]?.number ?? anc["CustomTemperature"]?.number
        let ancTint = anc["Tint"]?.number ?? anc["CustomTint"]?.number
        var temp: Double?, tint: Double?
        if let aT = ancT, let aTi = ancTint {
            let tAs: (Double, Double)? = t.photo.isAsShot && t.photo.temperature != nil && t.photo.tint != nil
                ? (t.photo.temperature!, t.photo.tint!)
                : asShot.entries[cacheKey(t.photo)].map { ($0.temperature, $0.tint) }
            let aAs = anchorAsShot
            if let ta = tAs, let aa = aAs, !otherCamera {
                temp = ta.0 * (aT / aa.0) * ratio
                tint = ta.1 + (aTi - aa.1)
            } else {
                temp = aT * ratio
                tint = aTi
            }
        }

        // Calibração de câmera
        var calibrated = false
        if s.applyCameraCalibration {
            let tc = library.calibration(for: t.meta.model)
            let ac = library.calibration(for: a.meta.model)
            var tempScale = 1.0, tintAdd = 0.0, adds = [String: Double]()
            if !otherCamera {
                if let c = tc, !c.isNeutral {
                    // Se a âncora já tem ajuste no painel Calibração, você calibrou à mão: não soma de novo.
                    let handCalibrated = c.adjustments.keys.contains { (anc[$0]?.number ?? 0) != 0 }
                    if !handCalibrated { tempScale = c.temperatureScale; tintAdd = c.tintOffset; adds = c.adjustments }
                }
            } else {
                if let c = tc, !c.isNeutral {
                    tempScale *= c.temperatureScale; tintAdd += c.tintOffset
                    for (k, v) in c.adjustments { adds[k, default: 0] += v }
                }
                if let c = ac, !c.isNeutral {
                    tempScale /= c.temperatureScale; tintAdd -= c.tintOffset
                    for (k, v) in c.adjustments { adds[k, default: 0] -= v }
                }
            }
            if tempScale != 1 || tintAdd != 0 || adds.values.contains(where: { $0 != 0 }) {
                calibrated = true
                if let tt = temp { temp = tt * tempScale }
                if let ti = tint { tint = ti + tintAdd }
                for (k, v) in adds { out[k] = .number(((out[k]?.number) ?? 0) + v) }
            }
        }
        if let tt = temp, let ti = tint {
            out["WhiteBalance"] = .string("Custom")
            out["Temperature"] = .number(max(2000, min(50000, tt.rounded())))
            out["Tint"] = .number(max(-150, min(150, ti.rounded())))
        }

        return PhotoResult(id: t.photo.id, name: t.photo.displayName, anchorId: a.photo.id, anchorName: a.photo.displayName,
                           confidence: confidence(score), score: round2(score), exposureDelta: round2(dE * 1000) / 1000,
                           calibrated: calibrated, otherCamera: otherCamera, settings: out)
    }
}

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
