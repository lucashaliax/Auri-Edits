import Foundation

/// Divide o projeto em cenas (por câmera) e sugere quais fotos editar como âncora.
///
/// Uma cena é uma sequência da mesma câmera no mesmo lugar e com a mesma luz. Se o usuário marcou onde
/// cada uma começa (Job.sceneStarts), valem as marcas dele.
/// A sugestão simula o Propagar: escolhe, em cada cena, as fotos que deixariam o maior número
/// de fotos com confiança alta, até que quase toda a cena esteja coberta.
public struct SceneOptions {
    public var sensitivity: Int = 3
    /// Quanto uma pausa entre dois trechos conta contra juntá-los, e o limite para juntar.
    var gapWeight = 1.5
    var mergeBelow = 3.0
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
    /// As cenas vieram das marcas do usuário (Job.sceneStarts).
    public var marked = false
    /// Cenas com foto para editar e nenhuma âncora dentro delas.
    public var scenesWithoutAnchor = 0
    /// Fotos em cenas pequenas demais para sugerir âncora e sem cobertura.
    public var smallUncovered = 0
    /// Âncoras que ainda têm a curva copiada de outra âncora numa propagação anterior.
    public var inheritedAnchors: [String] = []
    public init() {}
}

/// Onde cada cena começa (coleção "Início de cena"). Vale por câmera: câmera sem nenhuma marca usa as das outras.
struct SceneLines {
    typealias Key = (time: Double, name: String)
    private var byBody: [String: [Key]] = [:]
    private var all: [Key] = []

    init?(_ starts: [JobPhoto]) {
        for p in starts {
            guard let m = p.meta ?? p.captureTime.map({ _ in PhotoMeta(model: p.cameraModel ?? "", time: 0) }) else { continue }
            let a = p.adjusted(m)
            add(body: Analyzed.body(a.model, p.cameraSerial), (a.time, p.displayName))
        }
        if all.isEmpty { return nil }
        sort()
    }
    init(_ starts: [Analyzed]) { for a in starts { add(body: a.body, SceneLines.key(a)) }; sort() }

    private mutating func add(body: String, _ k: Key) { byBody[body, default: []].append(k); all.append(k) }
    private mutating func sort() { all.sort { $0 < $1 }; for b in byBody.keys { byBody[b]!.sort { $0 < $1 } } }
    static func key(_ a: Analyzed) -> Key { (a.meta.time, a.photo.displayName) }

    /// Começo da cena da foto e começo da cena seguinte.
    func span(_ t: Analyzed) -> (from: Key?, to: Key?) {
        let marks = byBody[t.body] ?? all, k = SceneLines.key(t)
        return (marks.last { $0 <= k }, marks.first { $0 > k })
    }
    static func contains(_ s: (from: Key?, to: Key?), _ a: Analyzed) -> Bool {
        let k = key(a)
        return (s.from.map { $0 <= k } ?? true) && (s.to.map { k < $0 } ?? true)
    }
    /// Fotos da mesma cena, entre as dadas (de qualquer câmera).
    func sameScene(_ t: Analyzed, _ list: [Analyzed]) -> [Analyzed] {
        let s = span(t)
        return list.filter { SceneLines.contains(s, $0) }
    }
}

extension Propagator {
    /// Medidas usadas só para dividir em cenas (pesos conferidos contra as 39 cenas marcadas pelo usuário).
    func sceneVector(_ a: Analyzed) -> [Double] {
        a.sqrtHist.map { $0 * 3 } + [a.features.rb * 2, a.features.gm * 2, a.features.logmean, a.meta.flashFired ? 2 : 0]
    }

    /// Cenas de uma câmera (fotos já em ordem de horário). Começa com cada foto sozinha e vai juntando os
    /// trechos vizinhos mais parecidos; pausa entre eles atrapalha a junção. Para quando os que sobram são diferentes.
    func segment(_ photos: [Analyzed], _ o: SceneOptions) -> [[Analyzed]] {
        guard !photos.isEmpty else { return [] }
        var segs = photos.enumerated().map { (first: $0.offset, n: 1.0, mean: sceneVector($0.element)) }
        func cost(_ k: Int) -> Double {
            let a = segs[k], b = segs[k + 1]
            var d = 0.0
            for i in 0..<min(a.mean.count, b.mean.count) { let x = a.mean[i] - b.mean[i]; d += x * x }
            let gap = max(0, photos[b.first].meta.time - photos[b.first - 1].meta.time) / 60
            return (a.n * b.n / (a.n + b.n) * d).squareRoot() + o.gapWeight * log1p(gap)
        }
        var costs = (0..<(segs.count - 1)).map(cost)
        while let k = costs.indices.min(by: { costs[$0] < costs[$1] }), costs[k] <= o.mergeBelow * o.factor {
            let a = segs[k], b = segs[k + 1], n = a.n + b.n
            segs[k] = (a.first, n, zip(a.mean, b.mean).map { ($0 * a.n + $1 * b.n) / n })
            segs.remove(at: k + 1); costs.remove(at: k)
            if k < costs.count { costs[k] = cost(k) }
            if k > 0 { costs[k - 1] = cost(k - 1) }
        }
        return segs.indices.map { i in Array(photos[segs[i].first..<(i + 1 < segs.count ? segs[i + 1].first : photos.count)]) }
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

        let byCam = Dictionary(grouping: all, by: { $0.body })
        let marks = SceneLines(job.sceneStarts ?? [])
        out.marked = marks != nil
        let cover = o.coverBelow ?? settings.highConfidenceBelow

        // Cenas de todas as câmeras em ordem de horário: a sugestão de uma câmera já conta como
        // âncora para a cena da outra câmera no mesmo momento.
        var segs = [(cam: String, photos: [Analyzed])]()
        for cam in byCam.keys.sorted() {
            let photos = byCam[cam]!.sorted { $0.meta.time < $1.meta.time || ($0.meta.time == $1.meta.time && $0.photo.displayName < $1.photo.displayName) }
            if let l = marks {
                var seg = [Analyzed]()
                for p in photos {
                    if let last = seg.last, !SceneLines.contains(l.span(last), p) { segs.append((cam, seg)); seg = [] }
                    seg.append(p)
                }
                segs.append((cam, seg))
            } else {
                for seg in segment(photos, o) { segs.append((cam, seg)) }
            }
        }
        let lines = marks ?? SceneLines(segs.map { $0.photos[0] })
        segs.sort { $0.photos[0].meta.time < $1.photos[0].meta.time || ($0.photos[0].meta.time == $1.photos[0].meta.time && $0.cam < $1.cam) }

        // Mesma régua do Propagar: aparência + tempo, e penalidade para âncora de outra câmera.
        func d(_ t: Analyzed, _ a: Analyzed) -> Double {
            distance(t, a) + (t.meta.model == a.meta.model ? 0 : settings.otherCameraPenalty)
        }
        var pool = anchors
        var id = 0
        for (cam, seg) in segs {
            id += 1
            // Melhor nota atual de cada foto com as âncoras (e sugestões) que já existem na mesma cena.
            let inScene = lines.sameScene(seg[0], pool)
            var best = seg.map { t in t.photo.isAnchor ? 0 : (inScene.map { d(t, $0) }.min() ?? .infinity) }
            if lines.sameScene(seg[0], anchors).isEmpty { out.scenesWithoutAnchor += 1 }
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
                // A primeira âncora de uma cena sem nenhuma é sempre sugerida, mesmo que cubra poucas fotos.
                guard let p = pick, p.1 >= o.minGroup || (suggested.isEmpty && inScene.isEmpty) else { break }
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
