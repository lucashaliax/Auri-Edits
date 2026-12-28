import Foundation
import CoreText
import AuriCore

// auri-engine: o motor do Auri Edits, chamado pelo plugin do Lightroom.
//
//   auri-engine propagate --job job.json --out result.json
//   auri-engine analyze --job job.json --out result.json   (renderizações do Lightroom)
//   auri-engine scenes --job job.json --out scenes.json
//   auri-engine config --job mudancas.json --out config.json  (câmeras, histórico e cache)
//   auri-engine fontes pasta                               (empresta as fontes da janela ao Lightroom)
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

case "fontes":
    // Registra as fontes da pasta só até o fim da sessão do Mac: nada é instalado, e o Lightroom já aberto as enxerga.
    let pasta = URL(fileURLWithPath: args.count > 1 ? args[1] : "", isDirectory: true)
    let fontes = ((try? FileManager.default.contentsOfDirectory(at: pasta, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "ttf" }
    if fontes.isEmpty { fail("Nenhuma fonte em \(pasta.path)") }
    for f in fontes {
        var e: Unmanaged<CFError>?
        if CTFontManagerRegisterFontsForURL(f as CFURL, .session, &e) { continue }
        let erro = e?.takeRetainedValue()
        if erro.map(CFErrorGetCode) != CTFontManagerError.alreadyRegistered.rawValue { fail("Não consegui usar \(f.lastPathComponent): \(erro.map(String.init(describing:)) ?? "?")") }
    }
    print("ok fontes=\(fontes.count)")

case "analyze":
    // auri-engine analyze --job job.json --out result.json
    // Mede as renderizações do Lightroom (renderPath) e guarda por foto.
    guard let jobPath = arg("--job", in: args), let outPath = arg("--out", in: args) else {
        fail("uso: auri-engine analyze --job job.json --out result.json")
    }
    guard let data = FileManager.default.contents(atPath: jobPath),
          let job = try? JSONDecoder().decode(Job.self, from: data) else { fail(tr("Arquivo de trabalho inválido: \(jobPath)", "Invalid job file: \(jobPath)")) }
    var cache = FeatureCache.load(catalog: job.catalog)
    var asShot = Store.asShot(catalog: job.catalog)
    let photos = job.photos.filter { $0.path != nil && $0.renderPath != nil }
    var entries = [(FeatureCache.Entry, AsShotCache.Entry?)?](repeating: nil, count: photos.count)
    var errors = [PhotoError]()
    let lock = NSLock()
    let stamp = ISO8601DateFormatter().string(from: Date())
    DispatchQueue.concurrentPerform(iterations: photos.count) { i in
        let p = photos[i]
        do {
            let (f, t, ti) = try ImageLoader.renderFeatures(renderPath: p.renderPath!)
            let m = (try? ImageLoader.readMeta(path: p.path!)).map { p.adjusted($0) }
            let wb = t.flatMap { t in ti.map { AsShotCache.Entry(temperature: t, tint: $0, model: m?.model ?? p.cameraModel ?? "", preview: true) } }
            lock.lock(); entries[i] = (.init(features: f, meta: m, source: "lightroom", date: stamp), wb); lock.unlock()
        } catch {
            lock.lock(); errors.append(PhotoError(id: p.id, name: p.displayName, message: "\(error)")); lock.unlock()
        }
    }
    var n = 0
    for (i, e) in entries.enumerated() {
        guard let e = e else { continue }
        cache.entries[photos[i].path!] = e.0; n += 1
        if let wb = e.1 { asShot.entries[photos[i].path!] = wb }
    }
    struct Out: Codable { var analyzed: Int; var errors: [PhotoError] }
    do {
        try cache.save(catalog: job.catalog)
        try Store.save(asShot, to: AuriPaths.asShot(catalog: job.catalog))
        try encoder.encode(Out(analyzed: n, errors: errors)).write(to: URL(fileURLWithPath: outPath), options: .atomic)
    } catch { fail(tr("Não consegui guardar as medidas: \(error)", "Could not store the measurements: \(error)")) }
    print("ok medidas=\(n) erros=\(errors.count) total=\(cache.entries.count) as-shot=\(entries.filter { $0?.1 != nil }.count)")

case "scenes":
    // auri-engine scenes --job job.json --out scenes.json [--extra-cache dir]
    // Divide em cenas por câmera e sugere âncoras. Usa só as medidas guardadas (rápido).
    guard let jobPath = arg("--job", in: args), let outPath = arg("--out", in: args) else {
        fail("uso: auri-engine scenes --job job.json --out scenes.json")
    }
    guard let data = FileManager.default.contents(atPath: jobPath) else { fail(tr("Não encontrei o arquivo \(jobPath)", "File not found: \(jobPath)")) }
    let job: Job
    do { job = try JSONDecoder().decode(Job.self, from: data) } catch { fail(tr("Arquivo de trabalho inválido: \(error)", "Invalid job file: \(error)")) }
    let extra = args.indices.filter { args[$0] == "--extra-cache" && $0 + 1 < args.count }.map { args[$0 + 1] }
    let features = FeatureCache.load(catalog: job.catalog, extraDirs: extra)
    let engine = Propagator(settings: Store.engineSettings(), library: Store.cameraLibrary())
    var opts = SceneOptions()
    if let s = job.options?.sceneSensitivity { opts.sensitivity = s }
    struct NotMeasured: Error {}
    var byLR = 0
    let countLock = NSLock()
    var out = engine.scenes(job: job, analyze: { p in
        if let m = p.meta, let f = p.features { return (m, f) }
        guard let path = p.path, let e = features.entries[path], let m = e.meta else {
            // Âncora editada antes de preparar: usa a prévia da câmera para ao menos situá-la na cena.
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
    catch { fail(tr("Não consegui gravar \(outPath): \(error)", "Could not write \(outPath): \(error)")) }
    print("ok fotos=\(out.photos) medidas=\(out.measured) cenas=\(out.scenes.count) sugeridas=\(out.suggestedIds.count)")

case "propagate":
    guard let jobPath = arg("--job", in: args), let outPath = arg("--out", in: args) else {
        fail("uso: auri-engine propagate --job job.json --out result.json")
    }
    guard let data = FileManager.default.contents(atPath: jobPath) else { fail(tr("Não encontrei o arquivo \(jobPath)", "File not found: \(jobPath)")) }
    var job: Job
    do { job = try JSONDecoder().decode(Job.self, from: data) } catch { fail(tr("Arquivo de trabalho inválido: \(error)", "Invalid job file: \(error)")) }

    // Fotos corrigidas à mão depois da última propagação.
    let recordURL = PropagatedRecord.url(catalog: job.catalog)
    var record = Store.load(PropagatedRecord.self, from: recordURL) ?? PropagatedRecord()
    let manual = Set(job.photos.filter { record.isManual($0) }.map { $0.id })
    let kept = job.options?.keepManualEdits == true ? manual : []
    job.photos.removeAll { kept.contains($0.id) }

    let library = Store.cameraLibrary()
    let settings = Store.engineSettings()
    let cache = Store.asShot(catalog: job.catalog)
    let engine = Propagator(settings: settings, library: library, asShot: cache)
    // Medidas: primeiro as do passo Preparar (renderização do Lightroom); na falta, a prévia da câmera.
    let extra = args.indices.filter { args[$0] == "--extra-cache" && $0 + 1 < args.count }.map { args[$0 + 1] }
    let features = FeatureCache.load(catalog: job.catalog, extraDirs: extra)
    var byLightroom = 0, byCamera = 0, anchorsByCamera = 0
    let countLock = NSLock()
    var result = engine.run(job: job) { p in
        if let path = p.path, let e = features.entries[path] {
            let m = try e.meta ?? ImageLoader.readMeta(path: path)
            countLock.lock(); if e.source == "lightroom" { byLightroom += 1 } else { byCamera += 1 }; countLock.unlock()
            return (m, e.features)
        }
        let r = try ImageLoader.analyze(p)
        countLock.lock(); byCamera += 1; if p.isAnchor { anchorsByCamera += 1 }; countLock.unlock()
        return r
    }
    result.stats.measuredByLightroom = byLightroom
    result.stats.measuredByCamera = byCamera
    result.kept = kept.sorted()
    if anchorsByCamera > 0 {
        result.warnings.append(tr(plural(anchorsByCamera, "foto-guia foi editada", "fotos-guia foram editadas") + " antes de Preparar. A comparação com as outras fotos é menos precisa: confira a exposição.",
                                  plural(anchorsByCamera, "guide photo was edited", "guide photos were edited") + " before Prepare. The comparison with the other photos is less accurate: check the exposure."))
    }
    if byCamera > 0 {
        result.warnings.append(tr(plural(byCamera, "foto não tinha medição do passo Preparar e foi medida", "fotos não tinham medição do passo Preparar e foram medidas") + " pela prévia da câmera, que é menos precisa. Use Preparar logo depois da seleção, antes de editar.",
                                  plural(byCamera, "photo had no measurement from Prepare and was measured", "photos had no measurement from Prepare and were measured") + " from the camera preview, which is less accurate. Use Prepare right after culling, before editing."))
    }
    if Store.camerasUnreadable {
        result.warnings.append(tr("O arquivo da calibração das câmeras (cameras.json) não pôde ser lido, então foram usados os valores de fábrica. Abra a pasta Calibração, espere o iCloud terminar e propague de novo.",
                                  "The camera calibration file (cameras.json) could not be read, so the factory values were used. Open the Calibração folder, wait for iCloud to finish and propagate again."))
        result.attention = true
    }

    // Âncoras que vieram de uma propagação anterior e mantêm a curva herdada.
    let inherited = record.inheritedCurves(anchors: job.photos.filter { $0.isAnchor })
    if !inherited.isEmpty {
        result.warnings.append(tr(plural(inherited.count, "foto-guia ainda tem", "fotos-guia ainda têm") + " a curva que o plugin copiou de outra: ",
                                  plural(inherited.count, "guide photo still has", "guide photos still have") + " the curve the plug-in copied from another one: ") +
            inherited.prefix(8).joined(separator: ", ") + (inherited.count > 8 ? "…" : "") +
            tr(". Se não foi de propósito, ajuste a curva delas e propague de novo.", ". If that was not on purpose, adjust their curve and propagate again."))
    }
    let photoById = Dictionary(job.photos.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    for r in result.results {
        guard let p = photoById[r.id], let path = p.path else { continue }
        record.entries[path] = .init(anchorName: r.anchorName, tone: PropagatedRecord.tone(of: r.settings),
                                     before: manual.contains(r.id) ? nil : p.settings.map(PropagatedRecord.tone))
    }
    do {
        try Store.save(engine.asShot, to: AuriPaths.asShot(catalog: job.catalog))
        try Store.save(record, to: recordURL)
    } catch {
        result.warnings.append(tr("Não consegui guardar o que foi aplicado em cada foto (\(error.localizedDescription)). No próximo Propagar, fotos que você não mexeu podem contar como corrigidas à mão.",
                                  "Could not store what was applied to each photo (\(error.localizedDescription)). On the next Propagate, photos you did not touch may count as corrected by hand."))
        result.attention = true
    }

    do {
        try encoder.encode(result).write(to: URL(fileURLWithPath: outPath), options: .atomic)
    } catch { fail(tr("Não consegui gravar \(outPath): \(error)", "Could not write \(outPath): \(error)")) }

    RunLog.save(command: "propagar", catalog: job.catalog, files: [(jobPath, "trabalho.json"), (outPath, "resposta.json")])

    // Histórico: um resumo por execução.
    let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
    try? Store.save(HistoryEntry(date: stamp, catalog: job.catalog, stats: result.stats, cameras: result.cameras,
                          warnings: result.warnings, errors: result.errors.count),
                    to: AuriPaths.history.appendingPathComponent("\(stamp).json"))
    // Guarda só os últimos 50 resumos (a janela lê todos ao abrir).
    let hist = ((try? FileManager.default.contentsOfDirectory(atPath: AuriPaths.history.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted()
    for old in hist.dropLast(50) { try? FileManager.default.removeItem(at: AuriPaths.history.appendingPathComponent(old)) }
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
        do { edits = try JSONDecoder().decode(ConfigEdits.self, from: data) } catch { fail(tr("Mudanças inválidas: \(error)", "Invalid changes: \(error)")) }
        catalogPath = edits.catalog
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        var lib = Store.cameraLibrary()
        let before = lib
        edits.apply(to: &lib, date: f.string(from: Date()))
        if lib != before {
            do { try Store.saveCameraLibrary(lib) } catch { fail(tr("Não consegui gravar a biblioteca: \(error)", "Could not save the library: \(error)")) }
        }
        if !edits.clearCache.isEmpty { CacheItem.clear(ids: edits.clearCache, catalog: catalogPath, keep: Set(edits.keepPaths)) }
    }
    let snap = ConfigSnapshot.load(catalog: catalogPath)
    do { try encoder.encode(snap).write(to: URL(fileURLWithPath: outPath), options: .atomic) }
    catch { fail(tr("Não consegui gravar \(outPath): \(error)", "Could not write \(outPath): \(error)")) }
    print("ok cameras=\(snap.library.cameras.count) historico=\(snap.history.count)")

default:
    fail("comando desconhecido: \(command)")
}
