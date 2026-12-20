import Foundation

/// Divide o casamento em cenas (por câmera) e sugere quais fotos editar como âncora.
///
/// Uma cena é uma sequência da mesma câmera sem pausa longa e sem mudança brusca de cor ou luz.
/// A sugestão simula o Propagar: escolhe, em cada cena, as fotos que deixariam o maior número
/// de fotos com confiança alta, até que quase toda a cena esteja coberta.
public struct SceneOptions {
    public var sensitivity: Int = 3
    public var gapSeconds = 240.0
    public var jump = 1.6
    /// Grupo mínimo de fotos descobertas que justifica mais uma âncora.
    public var minGroup = 6
    /// No máximo uma âncora sugerida a cada N fotos da cena (mais uma).
    public var photosPerExtraAnchor = 50
    public var maxPerScene = 5
    /// Nota abaixo da qual a foto já fica bem servida por uma âncora.
    /// nil = a mesma da confiança alta do Propagar (highConfidenceBelow).
    public var coverBelow: Double?
    public init() {}

    /// Fator das sensibilidades 1...5 (3 = padrão): menor fator, mais cortes.
    var factor: Double { [1.6, 1.25, 1.0, 0.8, 0.65][max(1, min(5, sensitivity)) - 1] }
}

public struct SceneResult: Codable {
    public var id: Int
    public var camera: String
    public var start: Double
    public var end: Double
    public var count: Int
    public var firstName: String
    public var lastName: String
    public var photoIds: [String]
    public var anchorIds: [String]
    public var suggestedIds: [String]
    /// Fotos que ainda ficariam sem confiança alta depois das sugestões.
    public var uncovered: Int
}

public struct ScenesOutput: Codable {
    public var photos = 0
    public var measured = 0
    public var measuredByLightroom = 0
    public var unmeasured = 0
    /// Fotos sem medida guardada (o passo Analisar mede estas).
    public var unmeasuredIds: [String] = []
    public var anchors = 0
    public var sensitivity = 3
    public var scenes: [SceneResult] = []
    public var suggestedIds: [String] = []
    public var scenesNeedingAnchor = 0
    public var scenesCovered = 0
    /// Fotos em cenas pequenas demais para sugerir âncora e sem cobertura.
    public var smallUncovered = 0
    /// Âncoras que ainda têm a curva copiada de outra âncora numa propagação anterior.
    public var inheritedAnchors: [String] = []
    public init() {}
}

extension Propagator {
    func sceneVector(_ a: Analyzed) -> [Double] {
        let s = settings
        var v = a.sqrtHist.map { $0 * s.histogramWeight }
        v.append(a.features.rb * s.colorWeight); v.append(a.features.gm * s.colorWeight)
        v.append(a.features.logmean * s.brightnessWeight)
        v.append(a.meta.flashFired ? s.flashPenalty : 0)
        return v
    }

    static func euclid(_ a: [Double], _ b: [Double]) -> Double {
        var s = 0.0
        for i in 0..<min(a.count, b.count) { let d = a[i] - b[i]; s += d * d }
        return s.squareRoot()
    }

    static func median(_ vs: [[Double]]) -> [Double] {
        guard let n = vs.first?.count else { return [] }
        return (0..<n).map { i in
            let c = vs.map { $0[i] }.sorted()
            return c.count % 2 == 1 ? c[c.count / 2] : (c[c.count / 2 - 1] + c[c.count / 2]) / 2
        }
    }

    /// Cortes de cena de uma câmera (fotos já em ordem de horário).
    func segment(_ photos: [Analyzed], _ o: SceneOptions) -> [[Analyzed]] {
        guard !photos.isEmpty else { return [] }
        let vec = photos.map(sceneVector)
        var segs: [[Int]] = [[0]]
        for i in 1..<max(1, photos.count) where photos.count > 1 {
            let cur = segs[segs.count - 1]
            let ref = Propagator.median(cur.suffix(8).map { vec[$0] })
            let gap = photos[i].meta.time - photos[i - 1].meta.time
            if gap > o.gapSeconds * o.factor || Propagator.euclid(vec[i], ref) > o.jump * o.factor {
                segs.append([i])
            } else {
                segs[segs.count - 1].append(i)
            }
        }
        // Pedaços de 1 ou 2 fotos (um flash, uma foto de detalhe) entram na cena vizinha mais próxima.
        var merged: [[Int]] = []
        for s in segs {
            if s.count < 3, let last = merged.last,
               photos[s[0]].meta.time - photos[last[last.count - 1]].meta.time <= o.gapSeconds * o.factor * 2.5 {
                merged[merged.count - 1].append(contentsOf: s)
            } else {
                merged.append(s)
            }
        }
        // Um pedaço pequeno no começo junta com o seguinte.
        if merged.count > 1, merged[0].count < 3 { merged[1].insert(contentsOf: merged[0], at: 0); merged.removeFirst() }
        return merged.map { $0.map { photos[$0] } }
    }

    public func scenes(job: Job, analyze: PhotoAnalyzer, options o: SceneOptions) -> ScenesOutput {
        var out = ScenesOutput()
        out.sensitivity = o.sensitivity
        out.photos = job.photos.count
        var all = [Analyzed]()
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: job.photos.count) { i in
            let p = job.photos[i]
            let inline: (PhotoMeta, Features)? = (p.meta != nil && p.features != nil) ? (p.meta!, p.features!) : nil
            guard let (m0, f) = inline ?? (try? analyze(p)) else { return }
            let a = Analyzed(photo: p, meta: p.adjusted(m0), features: f, sqrtHist: f.hist.map { $0.squareRoot() })
            lock.lock(); all.append(a); lock.unlock()
        }
        out.measured = all.count
        out.unmeasured = out.photos - all.count
        let measuredIds = Set(all.map { $0.photo.id })
        out.unmeasuredIds = job.photos.map { $0.id }.filter { !measuredIds.contains($0) }
        let anchors = all.filter { $0.photo.isAnchor }
        out.anchors = anchors.count

        // Câmera = modelo + número de série (quando houver).
        func key(_ a: Analyzed) -> String {
            if let s = a.photo.cameraSerial, !s.isEmpty { return a.meta.model + " #" + s }
            return a.meta.model
        }
        let byCam = Dictionary(grouping: all, by: key)
        let cover = o.coverBelow ?? settings.highConfidenceBelow

        // Cenas de todas as câmeras em ordem de horário: a sugestão de uma câmera já conta como
        // âncora para a cena da outra câmera no mesmo momento.
        var segs = [(cam: String, photos: [Analyzed])]()
        for cam in byCam.keys.sorted() {
            let photos = byCam[cam]!.sorted { $0.meta.time < $1.meta.time || ($0.meta.time == $1.meta.time && $0.photo.displayName < $1.photo.displayName) }
            for seg in segment(photos, o) { segs.append((cam, seg)) }
        }
        segs.sort { $0.photos[0].meta.time < $1.photos[0].meta.time || ($0.photos[0].meta.time == $1.photos[0].meta.time && $0.cam < $1.cam) }

        // Mesma régua do Propagar: aparência + tempo, e penalidade para âncora de outra câmera.
        func d(_ t: Analyzed, _ a: Analyzed) -> Double {
            distance(t, a) + (t.meta.model == a.meta.model ? 0 : settings.otherCameraPenalty)
        }
        var pool = anchors
        var id = 0
        for (cam, seg) in segs {
            id += 1
            // Melhor nota atual de cada foto com as âncoras (e sugestões) que já existem.
            var best = seg.map { t in t.photo.isAnchor ? 0 : (pool.map { d(t, $0) }.min() ?? .infinity) }
            var suggested = [Int]()
            let cap = min(o.maxPerScene, 1 + seg.count / o.photosPerExtraAnchor)
            let candidates = seg.indices.filter { !seg[$0].photo.isAnchor }
            while suggested.count < cap {
                let open = seg.indices.filter { best[$0] >= cover }
                if open.count < o.minGroup { break }
                // A foto que mais cobre fotos descobertas (desempate: menor soma de distâncias).
                var pick: (Int, Int, Double)?
                for c in candidates where !suggested.contains(c) {
                    var n = 0, sum = 0.0
                    for j in open { let dd = c == j ? 0 : d(seg[j], seg[c]); if dd < cover { n += 1 }; sum += min(dd, 10) }
                    if pick == nil || n > pick!.1 || (n == pick!.1 && sum < pick!.2) { pick = (c, n, sum) }
                }
                guard let p = pick, p.1 >= o.minGroup else { break }
                suggested.append(p.0)
                pool.append(seg[p.0])
                for j in seg.indices { best[j] = min(best[j], j == p.0 ? 0 : d(seg[j], seg[p.0])) }
            }
            let uncovered = seg.indices.filter { best[$0] >= cover }.count
            let anchorIds = seg.filter { $0.photo.isAnchor }.map { $0.photo.id }
            if !suggested.isEmpty { out.scenesNeedingAnchor += 1 } else if uncovered < o.minGroup { out.scenesCovered += 1 }
            if suggested.isEmpty && uncovered >= 1 && seg.count < o.minGroup * 2 { out.smallUncovered += uncovered }
            out.scenes.append(SceneResult(id: id, camera: cam, start: seg.first!.meta.time, end: seg.last!.meta.time,
                                          count: seg.count, firstName: seg.first!.photo.displayName, lastName: seg.last!.photo.displayName,
                                          photoIds: seg.map { $0.photo.id }, anchorIds: anchorIds,
                                          suggestedIds: suggested.map { seg[$0].photo.id }, uncovered: uncovered))
        }
        out.scenes.sort { $0.start < $1.start }
        for (i, _) in out.scenes.enumerated() { out.scenes[i].id = i + 1 }
        out.suggestedIds = out.scenes.flatMap { $0.suggestedIds }
        return out
    }
}
