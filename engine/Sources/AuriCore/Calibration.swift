import Foundation

// Calibração automática de câmeras.
//
// O plugin escolhe pares de fotos tiradas quase no mesmo instante pela câmera de referência
// (EOS R) e pela câmera nova, já editadas (âncoras ou propagadas), e exporta as duas como estão.
// Aqui medimos a diferença de cor que sobra entre as duas renderizações e calculamos a correção
// que vai por cima da edição: brancos → temperatura e tint; tons quentes (pele) → Primária Vermelha.
// Conferido com os pares da 6D do casamento teste: dá temperatura ×1,05, tint -1, matiz +5,
// saturação -11 (a v3 feita à mão foi ×1,04, -3, +5, -8).

// MARK: - Cor (sRGB → Lab D65)

enum ColorMath {
    static let toLinear: [Double] = (0..<256).map { i in
        let c = Double(i) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
    static let xn = 0.95047, zn = 1.08883

    @inline(__always) static func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116 }
    @inline(__always) static func fInv(_ t: Double) -> Double { let t3 = t * t * t; return t3 > 0.008856 ? t3 : (t - 16.0 / 116) / 7.787 }

    @inline(__always) static func lab(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> (Double, Double, Double) {
        let R = toLinear[Int(r)], G = toLinear[Int(g)], B = toLinear[Int(b)]
        let x = (0.4124 * R + 0.3576 * G + 0.1805 * B) / xn
        let y = 0.2126 * R + 0.7152 * G + 0.0722 * B
        let z = (0.0193 * R + 0.1192 * G + 0.9505 * B) / zn
        let fx = f(x), fy = f(y), fz = f(z)
        return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    }

    @inline(__always) static func gamma(_ c: Double) -> UInt8 {
        let v = c <= 0.0031308 ? 12.92 * c : 1.055 * pow(max(0, c), 1 / 2.4) - 0.055
        return UInt8(max(0, min(255, (v * 255).rounded())))
    }

    @inline(__always) static func rgb(_ L: Double, _ a: Double, _ b: Double) -> (UInt8, UInt8, UInt8) {
        let fy = (L + 16) / 116, fx = fy + a / 500, fz = fy - b / 200
        let x = fInv(fx) * xn, y = fInv(fy), z = fInv(fz) * zn
        let R = 3.2406 * x - 1.5372 * y - 0.4986 * z
        let G = -0.9689 * x + 1.8758 * y + 0.0415 * z
        let B = 0.0557 * x - 0.2040 * y + 1.0570 * z
        return (gamma(R), gamma(G), gamma(B))
    }

    static func hueDegrees(_ a: Double, _ b: Double) -> Double {
        var h = atan2(b, a) * 180 / .pi
        if h < 0 { h += 360 }
        return h
    }

    static func wrap(_ d: Double) -> Double {
        var x = d.truncatingRemainder(dividingBy: 360)
        if x > 180 { x -= 360 }
        if x < -180 { x += 360 }
        return x
    }
}

// MARK: - Medidas de uma renderização

/// Cor média dos brancos (neutros claros) e dos tons quentes (pele, madeira, luz quente).
public struct ColorStats: Codable, Equatable {
    public var whiteFraction = 0.0
    public var whiteA = 0.0
    public var whiteB = 0.0
    public var warmFraction = 0.0
    public var warmA = 0.0
    public var warmB = 0.0
    public var warmL = 0.0
    public var meanL = 0.0
    public init() {}

    public var warmHue: Double { ColorMath.hueDegrees(warmA, warmB) }
    public var warmChroma: Double { (warmA * warmA + warmB * warmB).squareRoot() }
    public var hasWhites: Bool { whiteFraction >= 0.004 }
    public var hasWarm: Bool { warmFraction >= 0.02 }

    public static func measure(_ img: RGBImage) -> ColorStats {
        var s = ColorStats()
        let n = img.width * img.height
        guard n > 0 else { return s }
        var wa = 0.0, wb = 0.0, wn = 0
        var ka = 0.0, kb = 0.0, kl = 0.0, kn = 0
        var lsum = 0.0
        let px = img.pixels
        var i = 0
        for _ in 0..<n {
            let r = px[i], g = px[i + 1], b = px[i + 2]
            i += 3
            let (L, A, B) = ColorMath.lab(r, g, b)
            lsum += L
            let c = (A * A + B * B).squareRoot()
            let clipped = r >= 250 || g >= 250 || b >= 250
            if L >= 62 && c <= 12 && !clipped {
                wa += A; wb += B; wn += 1
            } else if L >= 20 && L <= 90 && c >= 8 && c <= 60 && !clipped {
                let h = ColorMath.hueDegrees(A, B)
                if h >= 20 && h <= 80 { ka += A; kb += B; kl += L; kn += 1 }
            }
        }
        s.meanL = lsum / Double(n)
        if wn > 0 { s.whiteFraction = Double(wn) / Double(n); s.whiteA = wa / Double(wn); s.whiteB = wb / Double(wn) }
        if kn > 0 { s.warmFraction = Double(kn) / Double(n); s.warmA = ka / Double(kn); s.warmB = kb / Double(kn); s.warmL = kl / Double(kn) }
        return s
    }
}

// MARK: - Modelo de correção

/// Quanto cada ajuste do Lightroom move a cor, medido nos testes com a R8 e a 6D (dez/2026).
public enum CalibrationSlopes {
    /// ln(escala de temperatura) por unidade de b* nos brancos.
    public static let temperaturePerB = 0.035
    /// Unidades de tint por unidade de a* nos brancos.
    public static let tintPerA = 4.0
    /// Graus de matiz da pele por unidade de Primária Vermelha (matiz).
    public static let huePerRedHue = 0.65
    /// Fração de croma da pele por unidade de Primária Vermelha (saturação).
    public static let chromaPerRedSaturation = 0.008
    /// Limites de mudança por rodada (evita saltos em pares ruins).
    public static let maxHueStep = 12.0
    public static let maxSaturationStep = 15.0
}

/// Diferença de cor entre a foto da câmera nova e a da câmera de referência num par.
public struct PairMeasurement: Codable, Equatable {
    public var ref: ColorStats
    public var new: ColorStats
    /// Brancos: positivo = câmera nova mais magenta (a) / mais quente (b).
    public var deltaA: Double
    public var deltaB: Double
    /// Tons quentes, já descontada a diferença dos brancos: positivo = mais amarelo, negativo = mais vermelho.
    public var deltaHue: Double
    /// Croma dos tons quentes (nova / referência).
    public var chromaRatio: Double
    public var usableWhites: Bool
    public var usableWarm: Bool

    public static func measure(ref: RGBImage, new: RGBImage) -> PairMeasurement {
        compare(ref: ColorStats.measure(ref), new: ColorStats.measure(new))
    }

    public static func compare(ref r: ColorStats, new n: ColorStats) -> PairMeasurement {
        let whites = r.hasWhites && n.hasWhites
        let dA = whites ? n.whiteA - r.whiteA : 0
        let dB = whites ? n.whiteB - r.whiteB : 0
        let warm = r.hasWarm && n.hasWarm
        var dH = 0.0, ratio = 1.0
        if warm {
            let ca = n.warmA - dA, cb = n.warmB - dB
            dH = ColorMath.wrap(ColorMath.hueDegrees(ca, cb) - r.warmHue)
            let cc = (ca * ca + cb * cb).squareRoot()
            ratio = r.warmChroma > 0.5 ? cc / r.warmChroma : 1
        }
        return PairMeasurement(ref: r, new: n, deltaA: dA, deltaB: dB, deltaHue: dH, chromaRatio: ratio,
                               usableWhites: whites, usableWarm: warm)
    }

    public var isUsable: Bool { usableWhites || usableWarm }

    /// Valores que deixariam a câmera nova igual à referência, partindo dos valores aplicados no par.
    public func corrected(from applied: CalibrationValues) -> CalibrationValues {
        var out = applied
        if usableWhites {
            out.temperatureScale = applied.temperatureScale * exp(-CalibrationSlopes.temperaturePerB * deltaB)
            out.tintOffset = applied.tintOffset - CalibrationSlopes.tintPerA * deltaA
        }
        if usableWarm {
            let dh = max(-CalibrationSlopes.maxHueStep, min(CalibrationSlopes.maxHueStep, -deltaHue / CalibrationSlopes.huePerRedHue))
            let ds = max(-CalibrationSlopes.maxSaturationStep, min(CalibrationSlopes.maxSaturationStep,
                         -(chromaRatio - 1) / CalibrationSlopes.chromaPerRedSaturation))
            out.adjustments["RedHue"] = applied.adjustment("RedHue") + dh
            out.adjustments["RedSaturation"] = applied.adjustment("RedSaturation") + ds
        }
        return out
    }
}

public enum CalibrationQuality: String, Codable { case boa, razoavel, fraca }

public struct CalibrationEstimate: Codable, Equatable {
    public var proposed: CalibrationValues
    public var usedPairs: Int
    /// Diferença mediana que ainda sobra com os valores aplicados nesta rodada.
    public var medianDeltaA: Double
    public var medianDeltaB: Double
    public var medianDeltaHue: Double
    public var medianChromaRatio: Double
    /// Espalhamento entre os pares (tint e matiz): quanto menor, mais confiável.
    public var spreadTint: Double
    public var spreadHue: Double
    public var quality: CalibrationQuality
    /// A rodada já está dentro da margem de medição: pode aprovar.
    public var withinTolerance: Bool
}

public enum CalibrationEstimator {
    public static func median(_ xs: [Double]) -> Double {
        guard !xs.isEmpty else { return 0 }
        let s = xs.sorted(), m = s.count / 2
        return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
    }

    static func mad(_ xs: [Double]) -> Double {
        let m = median(xs)
        return median(xs.map { abs($0 - m) })
    }

    /// Combina os pares de uma rodada. `applied` é o que estava aplicado na foto da câmera nova.
    public static func estimate(applied: CalibrationValues, pairs: [PairMeasurement]) -> CalibrationEstimate? {
        let ok = pairs.filter { $0.isUsable }
        guard !ok.isEmpty else { return nil }
        let w = ok.filter { $0.usableWhites }, k = ok.filter { $0.usableWarm }
        let each = ok.map { $0.corrected(from: applied) }
        var p = applied
        if !w.isEmpty {
            let ws = w.map { $0.corrected(from: applied) }
            p.temperatureScale = median(ws.map { $0.temperatureScale })
            p.tintOffset = median(ws.map { $0.tintOffset })
        }
        if !k.isEmpty {
            let ks = k.map { $0.corrected(from: applied) }
            p.adjustments["RedHue"] = median(ks.map { $0.adjustment("RedHue") })
            p.adjustments["RedSaturation"] = median(ks.map { $0.adjustment("RedSaturation") })
        }
        p = rounded(p)
        let spreadTint = w.count > 1 ? mad(w.map { $0.corrected(from: applied).tintOffset }) : 0
        let spreadHue = k.count > 1 ? mad(k.map { $0.corrected(from: applied).adjustment("RedHue") }) : 0
        let dA = median(w.map { $0.deltaA }), dB = median(w.map { $0.deltaB })
        let dH = median(k.map { $0.deltaHue }), cr = k.isEmpty ? 1 : median(k.map { $0.chromaRatio })
        let quality: CalibrationQuality
        if ok.count >= 3 && w.count >= 2 && k.count >= 2 && spreadTint <= 3 && spreadHue <= 3 { quality = .boa }
        else if ok.count >= 2 && spreadTint <= 6 && spreadHue <= 6 { quality = .razoavel }
        else { quality = .fraca }
        _ = each
        let within = !w.isEmpty && !k.isEmpty && abs(dA) <= 0.6 && abs(dB) <= 0.6 && abs(dH) <= 1.5 && abs(cr - 1) <= 0.05
        return CalibrationEstimate(proposed: p, usedPairs: ok.count, medianDeltaA: dA, medianDeltaB: dB, medianDeltaHue: dH,
                                   medianChromaRatio: cr, spreadTint: spreadTint, spreadHue: spreadHue,
                                   quality: quality, withinTolerance: within)
    }

    /// Arredonda como o Lightroom aceita: temperatura com 3 casas, o resto inteiro.
    public static func rounded(_ v: CalibrationValues) -> CalibrationValues {
        var out = v
        out.temperatureScale = (v.temperatureScale * 1000).rounded() / 1000
        out.tintOffset = v.tintOffset.rounded()
        for (key, x) in v.adjustments { out.adjustments[key] = max(-100, min(100, x.rounded())) }
        return out
    }
}

// MARK: - Simulação para o antes e depois

public enum CalibrationPreview {
    /// Aproxima na imagem a mudança de `from` para `to` (só para mostrar; a conferência real é no Lightroom).
    public static func simulate(_ img: RGBImage, from a: CalibrationValues, to b: CalibrationValues) -> RGBImage {
        let shiftB = log(b.temperatureScale / a.temperatureScale) / CalibrationSlopes.temperaturePerB
        let shiftA = (b.tintOffset - a.tintOffset) / CalibrationSlopes.tintPerA
        let rot = (b.adjustment("RedHue") - a.adjustment("RedHue")) * CalibrationSlopes.huePerRedHue
        let sat = (b.adjustment("RedSaturation") - a.adjustment("RedSaturation")) * CalibrationSlopes.chromaPerRedSaturation
        if abs(shiftA) < 0.01 && abs(shiftB) < 0.01 && abs(rot) < 0.01 && abs(sat) < 0.0001 { return img }
        var out = img.pixels
        let n = img.width * img.height
        var i = 0
        for _ in 0..<n {
            var (L, A, B) = ColorMath.lab(out[i], out[i + 1], out[i + 2])
            let k = min(1.2, L / 70)
            A += shiftA * k; B += shiftB * k
            let c = (A * A + B * B).squareRoot()
            if c > 1 {
                let h = ColorMath.hueDegrees(A, B)
                let dist = abs(ColorMath.wrap(h - 50))
                let w = max(0, 1 - dist / 55) * min(1, c / 10)
                if w > 0 {
                    let nh = (h + rot * w) * .pi / 180
                    let nc = c * (1 + sat * w)
                    A = nc * cos(nh); B = nc * sin(nh)
                }
            }
            let (r, g, bb) = ColorMath.rgb(L, A, B)
            out[i] = r; out[i + 1] = g; out[i + 2] = bb
            i += 3
        }
        return RGBImage(width: img.width, height: img.height, pixels: out)
    }
}

// MARK: - Escolha dos pares

public struct CalibrationPairCandidate: Codable, Equatable {
    public var refId: String
    public var newId: String
    public var refName: String
    public var newName: String
    public var seconds: Double
    public var score: Double
}

public struct CalibrationModelCandidates: Codable {
    public var model: String
    public var inLibrary: Bool
    public var photos: Int
    public var pairs: [CalibrationPairCandidate]
    public init(model: String, inLibrary: Bool, photos: Int, pairs: [CalibrationPairCandidate]) {
        self.model = model; self.inLibrary = inLibrary; self.photos = photos; self.pairs = pairs
    }
}

public struct CalibrationPairsOutput: Codable {
    public var reference: String?
    public var models: [CalibrationModelCandidates] = []
    public var warnings: [String] = []
    public init(reference: String?) { self.reference = reference }
}

public struct PairPhoto {
    public var photo: JobPhoto
    public var meta: PhotoMeta
    public var features: Features?
    public init(photo: JobPhoto, meta: PhotoMeta, features: Features?) { self.photo = photo; self.meta = meta; self.features = features }
}

public enum PairFinder {
    /// Pares (referência, câmera nova) com poucos segundos de diferença, de momentos variados.
    public static func find(photos: [PairPhoto], reference: String, model: String,
                            maxSeconds: Double = 30, maxPairs: Int = 12, minGapSeconds: Double = 90) -> [CalibrationPairCandidate] {
        let refs = photos.filter { $0.meta.model == reference && !$0.photo.isAnchorBlackAndWhite }.sorted { $0.meta.time < $1.meta.time }
        let news = photos.filter { $0.meta.model == model && !$0.photo.isAnchorBlackAndWhite }
        guard !refs.isEmpty, !news.isEmpty else { return [] }
        let times = refs.map { $0.meta.time }
        var options = [(CalibrationPairCandidate, Double)]()
        for n in news {
            // busca binária do primeiro horário >= n - maxSeconds
            var lo = 0, hi = times.count
            let start = n.meta.time - maxSeconds
            while lo < hi { let m = (lo + hi) / 2; if times[m] < start { lo = m + 1 } else { hi = m } }
            var best: (PairPhoto, Double, Double)?
            var j = lo
            while j < refs.count && times[j] <= n.meta.time + maxSeconds {
                let r = refs[j]; j += 1
                if r.meta.flashFired != n.meta.flashFired { continue }
                let dt = abs(r.meta.time - n.meta.time)
                var score = dt / 15
                if let fr = r.features, let fn = n.features {
                    score += 2 * abs(fr.rb - fn.rb) + abs(fr.logmean - fn.logmean)
                } else { score += 0.5 }
                if best == nil || score < best!.2 { best = (r, dt, score) }
            }
            if let b = best {
                options.append((CalibrationPairCandidate(refId: b.0.photo.id, newId: n.photo.id, refName: b.0.photo.displayName,
                                                         newName: n.photo.displayName, seconds: (b.1 * 10).rounded() / 10,
                                                         score: (b.2 * 100).rounded() / 100), n.meta.time))
            }
        }
        options.sort { $0.0.score < $1.0.score }
        var chosen = [(CalibrationPairCandidate, Double)]()
        var usedRefs = Set<String>()
        for o in options where chosen.count < maxPairs {
            if usedRefs.contains(o.0.refId) { continue }
            if chosen.contains(where: { abs($0.1 - o.1) < minGapSeconds }) { continue }
            chosen.append(o); usedRefs.insert(o.0.refId)
        }
        return chosen.map { $0.0 }
    }
}

extension JobPhoto {
    /// Âncora em preto e branco não serve para medir cor.
    var isAnchorBlackAndWhite: Bool {
        if case .bool(true)? = settings?["ConvertToGrayscale"] { return true }
        return false
    }
}

// MARK: - Arquivos de uma calibração

/// Uma rodada gerada pelo plugin: calibracao/<modelo>/rodada-N/pares.json + as renderizações.
public struct CalibrationRound: Codable {
    public struct Photo: Codable {
        public var name: String
        public var path: String?
        /// Nome do arquivo JPEG dentro da pasta da rodada.
        public var render: String
        public init(name: String, path: String?, render: String) { self.name = name; self.path = path; self.render = render }
    }
    public struct Pair: Codable {
        public var ref: Photo
        public var new: Photo
        public var seconds: Double?
        public init(ref: Photo, new: Photo, seconds: Double?) { self.ref = ref; self.new = new; self.seconds = seconds }
    }
    public var version: Int
    public var model: String
    public var reference: String
    public var round: Int
    public var date: String
    public var catalog: String?
    /// Valores aplicados na foto da câmera nova, em relação à foto da referência.
    public var applied: CalibrationValues
    public var pairs: [Pair]

    enum CodingKeys: String, CodingKey { case version, model, reference, round, date, catalog, applied, pairs }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        model = try c.decode(String.self, forKey: .model)
        reference = try c.decodeIfPresent(String.self, forKey: .reference) ?? "Canon EOS R"
        round = try c.decodeIfPresent(Int.self, forKey: .round) ?? 1
        date = try c.decodeIfPresent(String.self, forKey: .date) ?? ""
        catalog = try c.decodeIfPresent(String.self, forKey: .catalog)
        applied = (try? c.decodeIfPresent(CalibrationValues.self, forKey: .applied)) ?? .zero
        // O Lua grava lista vazia como [] ou {}.
        pairs = (try? c.decodeIfPresent([Pair].self, forKey: .pairs)) ?? []
    }
    public init(version: Int = 1, model: String, reference: String, round: Int, date: String, catalog: String?,
                applied: CalibrationValues, pairs: [Pair]) {
        self.version = version; self.model = model; self.reference = reference; self.round = round
        self.date = date; self.catalog = catalog; self.applied = applied; self.pairs = pairs
    }
}

/// Estado de uma calibração em andamento, guardado pelo app.
public struct CalibrationSessionState: Codable, Equatable {
    public enum Status: String, Codable { case aberta, aprovada, descartada }
    public var status: Status = .aberta
    public var date: String = ""
    public var notes: String = ""
    public init() {}
}

public struct CalibrationSession {
    public var model: String
    public var folder: URL
    public var rounds: [(round: CalibrationRound, folder: URL)]
    /// Valores que o app propôs para a próxima rodada (o plugin aplica na conferência).
    public var next: CalibrationValues?
    public var state: CalibrationSessionState

    public var latest: (round: CalibrationRound, folder: URL)? { rounds.last }
    public var lastDate: String { latest?.round.date ?? state.date }
}

public enum CalibrationStore {
    public static func nextURL(_ folder: URL) -> URL { folder.appendingPathComponent("proxima.json") }
    public static func stateURL(_ folder: URL) -> URL { folder.appendingPathComponent("sessao.json") }

    public static func sessions(base: URL = AuriPaths.calibration) -> [CalibrationSession] {
        let fm = FileManager.default
        let dirs = ((try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? [])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        var out = [CalibrationSession]()
        for d in dirs {
            if let s = session(folder: d) { out.append(s) }
        }
        return out.sorted { $0.lastDate > $1.lastDate }
    }

    public static func session(folder d: URL) -> CalibrationSession? {
        let fm = FileManager.default
        let subs = ((try? fm.contentsOfDirectory(at: d, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("rodada-") }
        var rounds = [(round: CalibrationRound, folder: URL)]()
        for s in subs {
            if let r = Store.load(CalibrationRound.self, from: s.appendingPathComponent("pares.json")) { rounds.append((r, s)) }
        }
        rounds.sort { $0.round.round < $1.round.round }
        guard let model = rounds.last?.round.model else { return nil }
        return CalibrationSession(model: model, folder: d, rounds: rounds,
                                  next: Store.load(CalibrationValues.self, from: nextURL(d)),
                                  state: Store.load(CalibrationSessionState.self, from: stateURL(d)) ?? CalibrationSessionState())
    }
}
