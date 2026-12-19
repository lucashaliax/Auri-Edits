import Foundation
import AuriCore

// auri-engine: o motor do Auri Edits, chamado pelo plugin do Lightroom.
//
//   auri-engine propagate --job job.json --out result.json
//   auri-engine analyze --job job.json --out result.json   (renderizações do Lightroom)
//   auri-engine analyze arquivo.CR3 [...]                  (teste)
//   auri-engine calib-pairs --job job.json --out pairs.json  (pares para calibrar câmeras)
//   auri-engine config --job mudancas.json --out config.json  (janela do plugin: câmeras, ajustes, histórico)
//   auri-engine library
//   auri-engine version

func fail(_ msg: String, code: Int32 = 1) -> Never {
    FileHandle.standardError.write((msg + "\n").data(using: .utf8)!)
    exit(code)
}

func arg(_ name: String, in args: [String]) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

let encoder: JSONEncoder = {
    let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; return e
}()

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else { fail("uso: auri-engine propagate --job job.json --out result.json") }

switch command {
case "version", "--version":
    print("auri-engine \(AuriEngine.version)")

case "library":
    let lib = Store.cameraLibrary()
    print("Biblioteca: \(AuriPaths.cameras.path)")
    for c in lib.cameras {
        let adj = c.adjustments.keys.sorted().map { "\($0) \(c.adjustments[$0]!)" }.joined(separator: ", ")
        print("- \(c.model)\(c.isReference ? " (referência)" : ""): temperatura ×\(c.temperatureScale), tint \(c.tintOffset), \(adj)")
    }

case "analyze":
    // auri-engine analyze --job job.json --out result.json
    // Mede as renderizações do Lightroom (renderPath) e guarda por foto.
    if let jobPath = arg("--job", in: args), let outPath = arg("--out", in: args) {
        guard let data = FileManager.default.contents(atPath: jobPath),
              let job = try? JSONDecoder().decode(Job.self, from: data) else { fail("Arquivo de trabalho inválido: \(jobPath)") }
        var cache = FeatureCache.load(catalog: job.catalog)
        let photos = job.photos.filter { $0.path != nil && $0.renderPath != nil }
        var entries = [FeatureCache.Entry?](repeating: nil, count: photos.count)
        var errors = [PhotoError]()
        let lock = NSLock()
        let stamp = ISO8601DateFormatter().string(from: Date())
        DispatchQueue.concurrentPerform(iterations: photos.count) { i in
            let p = photos[i]
            do {
                let f = try ImageLoader.renderFeatures(renderPath: p.renderPath!)
                let m = (try? ImageLoader.readMeta(path: p.path!)).map { p.adjusted($0) }
                lock.lock(); entries[i] = .init(features: f, meta: m, source: "lightroom", date: stamp); lock.unlock()
            } catch {
                lock.lock(); errors.append(PhotoError(id: p.id, name: p.displayName, message: "\(error)")); lock.unlock()
            }
        }
        var n = 0
        for (i, e) in entries.enumerated() { if let e = e { cache.entries[photos[i].path!] = e; n += 1 } }
        do { try cache.save(catalog: job.catalog) } catch { fail("Não consegui guardar as medidas: \(error)") }
        struct Out: Codable { var analyzed: Int; var errors: [PhotoError]; var cached: Int }
        try? encoder.encode(Out(analyzed: n, errors: errors, cached: cache.entries.count)).write(to: URL(fileURLWithPath: outPath))
        print("ok medidas=\(n) erros=\(errors.count) total=\(cache.entries.count)")
    } else {
        for path in args.dropFirst() {
            do {
                let (m, f) = try ImageLoader.analyze(JobPhoto(id: path, path: path, isAnchor: false))
                let data = try encoder.encode(["meta": try JSONDecoder().decode(JSONValue.self, from: encoder.encode(m)),
                                               "features": try JSONDecoder().decode(JSONValue.self, from: encoder.encode(f))])
                print(path, String(data: data, encoding: .utf8)!)
            } catch { print(path, "ERRO:", error) }
        }
    }

case "scenes":
    // auri-engine scenes --job job.json --out scenes.json [--extra-cache dir]
    // Divide em cenas por câmera e sugere âncoras. Usa só as medidas guardadas (rápido).
    guard let jobPath = arg("--job", in: args), let outPath = arg("--out", in: args) else {
        fail("uso: auri-engine scenes --job job.json --out scenes.json")
    }
    guard let data = FileManager.default.contents(atPath: jobPath) else { fail("Não encontrei o arquivo \(jobPath)") }
    let job: Job
    do { job = try JSONDecoder().decode(Job.self, from: data) } catch { fail("Arquivo de trabalho inválido: \(error)") }
    let extra = args.indices.filter { args[$0] == "--extra-cache" && $0 + 1 < args.count }.map { args[$0 + 1] }
    let features = FeatureCache.load(catalog: job.catalog, extraDirs: extra)
    let engine = Propagator(settings: Store.engineSettings(), library: Store.cameraLibrary())
    var opts = SceneOptions()
    if let s = job.options?.sceneSensitivity { opts.sensitivity = s }
    if let c = ProcessInfo.processInfo.environment["AURI_COVER"].flatMap(Double.init) { opts.coverBelow = c }
    struct NotMeasured: Error {}
    var byLR = 0
    let countLock = NSLock()
    var out = engine.scenes(job: job, analyze: { p in
        if let m = p.meta, let f = p.features { return (m, f) }
        guard let path = p.path, let e = features.entries[path], let m = e.meta else {
            // Âncora editada antes de analisar: usa a prévia da câmera para ao menos situá-la na cena.
            if p.isAnchor, p.path != nil { return try ImageLoader.analyze(p) }
            throw NotMeasured()
        }
        if e.source == "lightroom" { countLock.lock(); byLR += 1; countLock.unlock() }
        return (m, e.features)
    }, options: opts)
    out.measuredByLightroom = byLR
    let record = Store.load(PropagatedRecord.self, from: PropagatedRecord.url(catalog: job.catalog)) ?? PropagatedRecord()
    out.inheritedAnchors = record.inheritedCurves(anchors: job.photos.filter { $0.isAnchor })
    do { try encoder.encode(out).write(to: URL(fileURLWithPath: outPath), options: .atomic) }
    catch { fail("Não consegui gravar \(outPath): \(error)") }
    RunLog.save(command: "cenas", catalog: job.catalog, files: [(jobPath, "trabalho.json"), (outPath, "resposta.json")])
    print("ok fotos=\(out.photos) medidas=\(out.measured) cenas=\(out.scenes.count) sugeridas=\(out.suggestedIds.count)")

case "calib-pairs":
    // auri-engine calib-pairs --job job.json --out pairs.json
    // Pares de fotos (câmera de referência × outra câmera) tiradas quase ao mesmo tempo.
    guard let jobPath = arg("--job", in: args), let outPath = arg("--out", in: args) else {
        fail("uso: auri-engine calib-pairs --job job.json --out pairs.json")
    }
    guard let data = FileManager.default.contents(atPath: jobPath) else { fail("Não encontrei o arquivo \(jobPath)") }
    let job: Job
    do { job = try JSONDecoder().decode(Job.self, from: data) } catch { fail("Arquivo de trabalho inválido: \(error)") }
    let library = Store.cameraLibrary()
    let features = FeatureCache.load(catalog: job.catalog)
    var list = [PairPhoto]()
    for p in job.photos {
        let cached = p.path.flatMap { features.entries[$0] }
        if let m = cached?.meta {
            list.append(PairPhoto(photo: p, meta: p.adjusted(m), features: cached?.features))
        } else if let t = p.captureTime, let model = p.cameraModel, !model.isEmpty {
            list.append(PairPhoto(photo: p, meta: PhotoMeta(model: model, time: t + 978_307_200), features: cached?.features))
        }
    }
    var out = CalibrationPairsOutput(reference: library.referenceModel)
    if let reference = library.referenceModel {
        let models = Set(list.map { $0.meta.model }).subtracting([reference]).sorted()
        for model in models where job.options?.calibrationModel == nil || job.options?.calibrationModel == model {
            let pairs = PairFinder.find(photos: list, reference: reference, model: model)
            out.models.append(CalibrationModelCandidates(model: model, inLibrary: library.calibration(for: model) != nil,
                                                         photos: list.filter { $0.meta.model == model }.count, pairs: pairs))
        }
        if !list.contains(where: { $0.meta.model == reference }) {
            out.warnings.append("Nenhuma foto da câmera de referência (\(reference)) nestas pastas.")
        }
    } else {
        out.warnings.append("A biblioteca não tem câmera de referência. Escolha uma no app Auri Edits.")
    }
    do { try encoder.encode(out).write(to: URL(fileURLWithPath: outPath), options: .atomic) }
    catch { fail("Não consegui gravar \(outPath): \(error)") }
    print("ok modelos=\(out.models.count) pares=\(out.models.map { $0.pairs.count }.reduce(0, +))")

case "propagate":
    guard let jobPath = arg("--job", in: args), let outPath = arg("--out", in: args) else {
        fail("uso: auri-engine propagate --job job.json --out result.json")
    }
    guard let data = FileManager.default.contents(atPath: jobPath) else { fail("Não encontrei o arquivo \(jobPath)") }
    let job: Job
    do { job = try JSONDecoder().decode(Job.self, from: data) } catch { fail("Arquivo de trabalho inválido: \(error)") }

    let library = Store.cameraLibrary()
    let settings = Store.engineSettings()
    let cache = Store.load(AsShotCache.self, from: AuriPaths.asShotCache) ?? AsShotCache()
    let engine = Propagator(settings: settings, library: library, asShot: cache)
    // Medidas: primeiro as do passo Analisar (renderização do Lightroom); na falta, a prévia da câmera.
    let extra = args.indices.filter { args[$0] == "--extra-cache" && $0 + 1 < args.count }.map { args[$0 + 1] }
    let features = FeatureCache.load(catalog: job.catalog, extraDirs: extra)
    var byLightroom = 0, byCamera = 0
    let countLock = NSLock()
    var result = engine.run(job: job) { p in
        if let path = p.path, let e = features.entries[path] {
            let m = try e.meta ?? ImageLoader.readMeta(path: path)
            countLock.lock(); if e.source == "lightroom" { byLightroom += 1 } else { byCamera += 1 }; countLock.unlock()
            return (m, e.features)
        }
        let r = try ImageLoader.analyze(p)
        countLock.lock(); byCamera += 1; countLock.unlock()
        return r
    }
    result.stats.measuredByLightroom = byLightroom
    result.stats.measuredByCamera = byCamera
    if byCamera > 0 {
        result.warnings.append("\(byCamera) fotos não tinham medição do passo Analisar e foram medidas pela prévia da câmera, que é menos precisa. Rode \"Analisar fotos\" logo depois da seleção, antes de editar as âncoras.")
    }
    try? Store.save(engine.asShot, to: AuriPaths.asShotCache)

    // Âncoras que vieram de uma propagação anterior e mantêm a curva herdada.
    let recordURL = PropagatedRecord.url(catalog: job.catalog)
    var record = Store.load(PropagatedRecord.self, from: recordURL) ?? PropagatedRecord()
    let inherited = record.inheritedCurves(anchors: job.photos.filter { $0.isAnchor })
    if !inherited.isEmpty {
        result.warnings.append("\(inherited.count) âncoras ainda têm a curva que o plugin copiou de outra âncora: " +
            inherited.prefix(8).joined(separator: ", ") + (inherited.count > 8 ? "…" : "") +
            ". Se não foi de propósito, ajuste a curva delas e propague de novo.")
    }
    let pathById = Dictionary(job.photos.map { ($0.id, $0.path) }, uniquingKeysWith: { a, _ in a })
    for r in result.results {
        guard let path = pathById[r.id] ?? nil else { continue }
        record.entries[path] = .init(anchorName: r.anchorName, tone: PropagatedRecord.tone(of: r.settings))
    }
    try? Store.save(record, to: recordURL)

    do {
        try encoder.encode(result).write(to: URL(fileURLWithPath: outPath), options: .atomic)
    } catch { fail("Não consegui gravar \(outPath): \(error)") }

    RunLog.save(command: "propagar", catalog: job.catalog, files: [(jobPath, "trabalho.json"), (outPath, "resposta.json")])

    // Histórico: um resumo por execução.
    let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
    try? Store.save(HistoryEntry(date: stamp, catalog: job.catalog, stats: result.stats, cameras: result.cameras,
                          warnings: result.warnings, errors: result.errors.count),
                    to: AuriPaths.history.appendingPathComponent("\(stamp).json"))
    let s = result.stats
    print("ok fotos=\(s.targets) ancoras=\(s.anchors) alta=\(s.alta) media=\(s.media) baixa=\(s.baixa) erros=\(result.errors.count) tempo=\(String(format: "%.1f", s.seconds))s")

case "config":
    // Lê (e, se pedido, muda) a biblioteca de câmeras e os ajustes do motor; devolve tudo para a janela.
    guard let jobPath = arg("--job", in: args), let outPath = arg("--out", in: args) else {
        fail("uso: auri-engine config --job mudancas.json --out config.json")
    }
    var catalogPath: String?
    if let data = FileManager.default.contents(atPath: jobPath), !data.isEmpty {
        let edits: ConfigEdits
        do { edits = try JSONDecoder().decode(ConfigEdits.self, from: data) } catch { fail("Mudanças inválidas: \(error)") }
        catalogPath = edits.catalog
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        var lib = Store.cameraLibrary()
        let before = lib
        edits.apply(to: &lib, date: f.string(from: Date()))
        if lib != before {
            do { try Store.saveCameraLibrary(lib) } catch { fail("Não consegui gravar a biblioteca: \(error)") }
        }
        if edits.resetSettings {
            do { try Store.saveEngineSettings(EngineSettings()) } catch { fail("Não consegui gravar os ajustes: \(error)") }
        } else if let s = edits.settings {
            do { try Store.saveEngineSettings(s) } catch { fail("Não consegui gravar os ajustes: \(error)") }
        }
        if !edits.clearCache.isEmpty { CacheItem.clear(ids: edits.clearCache, catalog: catalogPath, keep: Set(edits.keepPaths)) }
    }
    let snap = ConfigSnapshot.load(catalog: catalogPath)
    do { try encoder.encode(snap).write(to: URL(fileURLWithPath: outPath), options: .atomic) }
    catch { fail("Não consegui gravar \(outPath): \(error)") }
    print("ok cameras=\(snap.library.cameras.count) historico=\(snap.history.count)")

default:
    fail("comando desconhecido: \(command)")
}
