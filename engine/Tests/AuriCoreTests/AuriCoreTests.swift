import XCTest
@testable import AuriCore

final class AuriCoreTests: XCTestCase {
    func testExactCameraMatch() {
        let lib = CameraLibrary.defaults
        XCTAssertTrue(lib.calibration(for: "Canon EOS R")!.isReference)
        XCTAssertEqual(lib.calibration(for: "Canon EOS R8")!.tintOffset, 0)
        XCTAssertEqual(lib.calibration(for: "Canon EOS R8")!.adjustments["RedHue"], 2)
        XCTAssertNil(lib.calibration(for: "Canon EOS R5"))
    }

    func testExifDate() {
        XCTAssertEqual(PhotoMeta.parseExifDate("1970:01:01 00:01:00"), 60)
        XCTAssertEqual(PhotoMeta.parseExifDate("1970:01:01 00:01:00", subsec: "5"), 60.5)
    }

    func testFilterKeepsGlobalsOnly() {
        let s: DevelopSettings = ["Exposure2012": .number(0.3), "Temperature": .number(5000), "CropTop": .number(0.1),
                                  "ToneCurvePV2012": .array([.number(0), .number(0), .number(255), .number(255)]),
                                  "MaskGroupBasedCorrections": .array([.object([:])])]
        let f = SettingsFilter.globalOnly(s)
        XCTAssertEqual(Set(f.keys), ["Exposure2012", "ToneCurvePV2012"])
    }

    func testSameSceneKeepsAnchorWhiteBalance() {
        let feat = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: 0.2, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
        var darker = feat; darker.logmean = -2.5; darker.rb = 0.3
        let anchor = JobPhoto(id: "a", name: "A", isAnchor: true,
                              settings: ["Exposure2012": .number(0.2), "Temperature": .number(5200), "Tint": .number(18), "WhiteBalance": .string("Custom")],
                              whiteBalance: "Custom", temperature: 5200, tint: 18,
                              meta: PhotoMeta(model: "Canon EOS R", time: 1000), features: feat)
        let target = JobPhoto(id: "t", name: "T", isAnchor: false, whiteBalance: "As Shot", temperature: 4600, tint: 14,
                              meta: PhotoMeta(model: "Canon EOS R", time: 1010), features: darker)
        let asShot = JobPhoto(id: "s", name: "S", isAnchor: false, whiteBalance: "As Shot", temperature: 4600, tint: 14,
                              meta: PhotoMeta(model: "Canon EOS R", time: 990), features: feat)
        let r = Propagator(settings: EngineSettings(), library: .defaults)
            .run(job: Job(photos: [anchor, target, asShot])) { _ in throw ImageLoaderError.unsupported("") }
        let t = r.results.first { $0.id == "t" }!
        XCTAssertEqual(t.anchorId, "a")
        XCTAssertEqual(t.confidence, .alta)
        XCTAssertEqual(t.settings["Temperature"]?.number ?? 0, 5200, accuracy: 15)
        XCTAssertEqual(t.settings["Tint"]?.number, 18)
        XCTAssertGreaterThan(t.settings["Exposure2012"]?.number ?? 0, 0.45) // mais escura: sobe a exposição
        XCTAssertFalse(t.calibrated)
    }

    // Escolhas da janela (brilho e quantas conferir): mudam só o resultado, nunca a âncora escolhida.
    func testWindowChoicesDoNotChangeAnchor() {
        func f(_ rb: Double, _ l: Double) -> Features { Features(logmean: l, p5: -5, p50: -2, p95: 0, clip: 0, rb: rb, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16)) }
        let near = JobPhoto(id: "perto", isAnchor: true, settings: [:], meta: PhotoMeta(model: "Canon EOS R", time: 0), features: f(0.6, -2))
        let like = JobPhoto(id: "parecida", isAnchor: true, settings: [:], meta: PhotoMeta(model: "Canon EOS R", time: 120), features: f(0.2, -2))
        let t = JobPhoto(id: "t", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: 10), features: f(0.2, -3))
        func run(_ strength: Double?, _ review: Double?) -> PhotoResult {
            var o = JobOptions(); o.exposureStrength = strength; o.reviewBelow = review
            return Propagator(settings: EngineSettings(), library: .defaults)
                .run(job: Job(options: o, photos: [near, like, t])) { _ in throw ImageLoaderError.unsupported("") }.results[0]
        }
        let base = run(nil, nil), low = run(0.5, 0.1), one = run(1, 2)
        XCTAssertEqual(base.anchorId, "perto")   // a mais próxima no tempo, dentro da margem
        XCTAssertEqual(low.anchorId, base.anchorId)
        XCTAssertEqual(base.confidence, .alta)
        XCTAssertEqual(low.confidence, .media)
        XCTAssertEqual(low.exposureDelta, base.exposureDelta / 2, accuracy: 0.002)
        XCTAssertEqual(one.settings, base.settings)
        XCTAssertEqual(one.confidence, base.confidence)
    }

    // EOSR1457/EOSR2388: foto entre duas vizinhas que usam a mesma âncora segue essa âncora.
    func testNeighborsPullOutlierToTheirAnchor() {
        func f(_ rb: Double) -> Features { Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: rb, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16)) }
        let a1 = JobPhoto(id: "a1", isAnchor: true, settings: ["Tint": .number(30), "Temperature": .number(5987)], meta: PhotoMeta(model: "Canon EOS R", time: -5), features: f(0.2))
        let a2 = JobPhoto(id: "a2", isAnchor: true, settings: ["Tint": .number(17), "Temperature": .number(5919)], meta: PhotoMeta(model: "Canon EOS R", time: 300), features: f(1.2))
        let p = JobPhoto(id: "p", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: 0), features: f(0.2))
        let m = JobPhoto(id: "m", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: 10), features: f(1.2))
        let n = JobPhoto(id: "n", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: 20), features: f(0.2))
        let r = Propagator(settings: EngineSettings(), library: .defaults)
            .run(job: Job(photos: [a1, a2, p, m, n])) { _ in throw ImageLoaderError.unsupported("") }
        XCTAssertEqual(r.results.first { $0.id == "m" }?.anchorId, "a1")
    }

    // EOSR0855: a âncora das vizinhas é de outra câmera; a foto do meio converte o balanço de branco.
    func testNeighborsAnchorFromOtherCameraIsMarkedOtherCamera() {
        func f(_ rb: Double) -> Features { Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: rb, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16)) }
        let a1 = JobPhoto(id: "a1", isAnchor: true, settings: ["Tint": .number(14), "Temperature": .number(5700)], meta: PhotoMeta(model: "Canon EOS R", time: -5), features: f(0.2))
        let a2 = JobPhoto(id: "a2", isAnchor: true, settings: ["Tint": .number(5), "Temperature": .number(6119)], meta: PhotoMeta(model: "Canon EOS R8", time: 300), features: f(1.2))
        let p = JobPhoto(id: "p", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R8", time: 0), features: f(0.2))
        let m = JobPhoto(id: "m", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R8", time: 10), features: f(1.2))
        let n = JobPhoto(id: "n", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R8", time: 20), features: f(0.2))
        let r = Propagator(settings: EngineSettings(), library: .defaults)
            .run(job: Job(photos: [a1, a2, p, m, n])) { _ in throw ImageLoaderError.unsupported("") }
        let mid = r.results.first { $0.id == "m" }
        XCTAssertEqual(mid?.anchorId, "a1")
        XCTAssertEqual(mid?.otherCamera, true)
    }

    // Calibração ilegível (iCloud sincronizando, erro de digitação): o motor não grava os padrões por cima.
    func testUnreadableCalibrationIsNotOverwritten() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("auri-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir); unsetenv("AURI_CONFIG_DIR"); unsetenv("AURI_SUPPORT_DIR") }
        setenv("AURI_CONFIG_DIR", dir.path, 1); setenv("AURI_SUPPORT_DIR", dir.path, 1)
        let broken = Data("{ \"cameras\": [ quebrado".utf8)
        for name in ["cameras.json", "settings.json"] { try broken.write(to: dir.appendingPathComponent(name)) }
        XCTAssertEqual(Store.cameraLibrary(), .defaults)
        XCTAssertEqual(Store.engineSettings(), EngineSettings())
        for name in ["cameras.json", "settings.json"] {
            XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent(name)), broken)
        }
    }

    // Âncora R8 só com RedHue mexido à mão: o RedSaturation da câmera ainda falta, e nada sai invertido em outra câmera.
    func testPanelIsCheckedPerControl() {
        let f = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: 0.1, gm: 0.1, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
        let a = JobPhoto(id: "a", isAnchor: true, settings: ["RedHue": .number(6), "RedSaturation": .number(0)], meta: PhotoMeta(model: "Canon EOS R8", time: 0), features: f)
        let r8 = JobPhoto(id: "r8", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R8", time: 10), features: f)
        let r = JobPhoto(id: "r", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: 10), features: f)
        let out = Propagator(settings: EngineSettings(), library: .defaults).run(job: Job(photos: [a, r8, r])) { _ in throw ImageLoaderError.unsupported("") }
        XCTAssertEqual(out.anchorUpdates.first?.settings, ["RedSaturation": .number(-3)])
        func value(_ id: String, _ k: String) -> Double? { out.results.first { $0.id == id }?.settings[k]?.number }
        XCTAssertEqual(value("r8", "RedHue"), 6); XCTAssertEqual(value("r8", "RedSaturation"), -3)
        XCTAssertEqual(value("r", "RedHue"), 4); XCTAssertEqual(value("r", "RedSaturation"), 0)
    }

    func testManualEditAfterPropagationIsRecognized() {
        var rec = PropagatedRecord()
        rec.entries["/x"] = .init(anchorName: "a", tone: ["Exposure2012": .number(0.62), "Temperature": .number(5700)],
                                  before: ["Exposure2012": .number(0.1), "Temperature": .number(5000)])
        func manual(_ e: Double, _ t: Double, wb: String = "Custom", path: String = "/x") -> Bool {
            rec.isManual(JobPhoto(id: "p", path: path, isAnchor: false, settings: ["Exposure2012": .number(e), "Temperature": .number(t)], whiteBalance: wb))
        }
        XCTAssertFalse(manual(0.62, 5701))                 // como o plugin deixou
        XCTAssertFalse(manual(0.1, 5000))                  // propagação cancelada antes desta foto
        XCTAssertTrue(manual(0.9, 5700))                   // corrigida à mão
        XCTAssertFalse(manual(0, 5200, wb: "As Shot"))     // redefinida
        XCTAssertFalse(manual(0.9, 5700, path: "/nova"))   // nunca propagada
    }

    // Com as cenas marcadas, a âncora da própria cena ganha da mais parecida de outra cena.
    func testMarkedScenesLimitAnchors() {
        func photo(_ id: String, _ t: Double, _ rb: Double, model: String = "Canon EOS R", temp: Double? = nil) -> JobPhoto {
            let f = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: rb, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
            return JobPhoto(id: id, name: id, isAnchor: temp != nil, settings: temp.map { ["Temperature": .number($0), "Tint": .number(0)] },
                            whiteBalance: "As Shot", temperature: 5000, tint: 0, meta: PhotoMeta(model: model, time: t), features: f)
        }
        // Cenas: 0–99, 100–4999, 5000 em diante (sem âncora). "b" parece mais com a1; "c" é da outra câmera, sem marcas.
        let a1 = photo("a1", 0, 0.2, temp: 6000), a2 = photo("a2", 100, 0.6, temp: 4000)
        let b = photo("b", 110, 0.2), far = photo("far", 4900, 0.6), c = photo("c", 120, 0.2, model: "Canon EOS R8"), d = photo("d", 5000, 0.6)
        let job = Job(photos: [a1, a2, b, far, c, d], sceneStarts: [a1, a2, d])
        let p = Propagator(settings: EngineSettings(), library: .defaults)
        let out = p.run(job: job) { _ in throw ImageLoaderError.unsupported("") }
        func r(_ id: String) -> PhotoResult { out.results.first { $0.id == id }! }
        XCTAssertEqual(r("b").anchorId, "a2"); XCTAssertEqual(r("c").anchorId, "a2")
        XCTAssertEqual(r("far").settings["Temperature"]?.number, 4000)   // mesma cena, 80 min depois: copia
        XCTAssertFalse(r("b").otherScene)
        XCTAssertTrue(r("d").otherScene); XCTAssertNotEqual(r("d").confidence, .alta)
        XCTAssertEqual(out.stats.otherScene, 1)
        let sc = p.scenes(job: job, analyze: { _ in throw ImageLoaderError.unsupported("") }, options: SceneOptions())
        XCTAssertTrue(sc.marked); XCTAssertEqual(sc.scenesWithoutAnchor, 1)
        XCTAssertEqual(sc.scenes.filter { $0.camera == "Canon EOS R" }.map { $0.count }, [1, 3, 1])
        // Sem marcas: como antes, a mais parecida.
        let old = p.run(job: Job(photos: job.photos)) { _ in throw ImageLoaderError.unsupported("") }
        XCTAssertEqual(old.results.first { $0.id == "d" }?.otherScene, false)
    }

    // Dois corpos do mesmo modelo não são vizinhos um do outro.
    func testSameModelBodiesAreSeparate() {
        func f(_ rb: Double) -> Features { Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: rb, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16)) }
        func photo(_ id: String, _ t: Double, _ rb: Double, _ serial: String, anchor: Bool = false) -> JobPhoto {
            var p = JobPhoto(id: id, isAnchor: anchor, settings: anchor ? [:] : nil, meta: PhotoMeta(model: "Canon EOS R", time: t), features: f(rb))
            p.cameraSerial = serial; return p
        }
        let job = Job(photos: [photo("a1", -5, 0.2, "1", anchor: true), photo("a2", 300, 1.2, "2", anchor: true),
                               photo("p", 0, 0.2, "1"), photo("m", 10, 1.2, "2"), photo("n", 20, 0.2, "1")])
        let r = Propagator(settings: EngineSettings(), library: .defaults).run(job: job) { _ in throw ImageLoaderError.unsupported("") }
        XCTAssertEqual(r.results.first { $0.id == "m" }?.anchorId, "a2")
    }

    // Sequência do véu: mais branco no quadro, brancos no mesmo lugar do histograma → exposição da âncora.
    func testWhitesInHistogramLimitExposureCompensation() {
        func f(_ logmean: Double, _ p95: Double) -> Features { Features(logmean: logmean, p5: -5, p50: -2, p95: p95, clip: 0.03, rb: 0.1, gm: 0.1, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16)) }
        let a = JobPhoto(id: "a", isAnchor: true, settings: ["Exposure2012": .number(0.62)], meta: PhotoMeta(model: "Canon EOS R", time: 0, shutter: 1.0 / 2500, fNumber: 1.4), features: f(-2.67, -0.15))
        let veil = JobPhoto(id: "v", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: 30, shutter: 1.0 / 2500, fNumber: 1.4), features: f(-1.5, -0.15))
        let r = Propagator(settings: EngineSettings(), library: .defaults)
            .run(job: Job(photos: [a, veil])) { _ in throw ImageLoaderError.unsupported("") }
        XCTAssertEqual(r.results.first { $0.id == "v" }?.settings["Exposure2012"]?.number, 0.62)
    }

    // EOSR1474: na mesma sequência, a âncora mais próxima no tempo ganha se for quase tão parecida.
    func testNearestAnchorInSequenceWins() {
        func f(_ rb: Double) -> Features { Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: rb, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16)) }
        let a1 = JobPhoto(id: "a1", isAnchor: true, settings: ["Temperature": .number(5987), "Tint": .number(30)],
                          meta: PhotoMeta(model: "Canon EOS R", time: 0), features: f(0.2))
        let a2 = JobPhoto(id: "a2", isAnchor: true, settings: ["Temperature": .number(5919), "Tint": .number(17)],
                          meta: PhotoMeta(model: "Canon EOS R", time: 50), features: f(0.45))
        let close = JobPhoto(id: "c", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: 8), features: f(0.4))
        let unlike = JobPhoto(id: "u", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: 8), features: f(1.2))
        let r = Propagator(settings: EngineSettings(), library: .defaults)
            .run(job: Job(photos: [a1, a2, close, unlike])) { _ in throw ImageLoaderError.unsupported("") }
        XCTAssertEqual(r.results.first { $0.id == "c" }?.anchorId, "a1")
        XCTAssertEqual(r.results.first { $0.id == "u" }?.anchorId, "a2") // a1 ficaria sem confiança alta
    }

    // Câmera em AWB: na mesma cena copia o balanço da âncora; em outro momento segue o As Shot da foto.
    func testAutoWhiteBalanceSameSceneCopiesAnchor() {
        let feat = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: 0.2, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
        let anchor = JobPhoto(id: "a", isAnchor: true, settings: ["Temperature": .number(5919), "Tint": .number(17), "WhiteBalance": .string("Custom")],
                              whiteBalance: "Custom", temperature: 5919, tint: 17,
                              meta: PhotoMeta(model: "Canon EOS R", time: 0), features: feat)
        let anchorAsShot = JobPhoto(id: "s", isAnchor: false, whiteBalance: "As Shot", temperature: 5700, tint: 14,
                                    meta: PhotoMeta(model: "Canon EOS R", time: -5), features: feat)
        let near = JobPhoto(id: "n", isAnchor: false, whiteBalance: "As Shot", temperature: 6100, tint: 20,
                            meta: PhotoMeta(model: "Canon EOS R", time: 30), features: feat)
        let later = JobPhoto(id: "l", isAnchor: false, whiteBalance: "As Shot", temperature: 6100, tint: 20,
                             meta: PhotoMeta(model: "Canon EOS R", time: 1800), features: feat)
        let r = Propagator(settings: EngineSettings(), library: .defaults)
            .run(job: Job(photos: [anchor, anchorAsShot, near, later])) { _ in throw ImageLoaderError.unsupported("") }
        let n = r.results.first { $0.id == "n" }!, l = r.results.first { $0.id == "l" }!
        XCTAssertEqual(n.settings["Temperature"]?.number, 5919)
        XCTAssertEqual(n.settings["Tint"]?.number, 17)
        XCTAssertEqual(l.settings["Tint"]?.number, 23) // 20 + (17 − 14)
    }

    // Casos dos exports "Calibration test/v 0.4.0" (IMG_7174 → IMG_7177): R8 copiando âncora R8.
    // v0.5.0: balanço de branco igual ao da âncora; painel Calibração da R8 sempre.
    func testSameCameraKeepsWhiteBalanceAndGetsPanel() {
        let feat = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: 0.2, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
        let anchor = JobPhoto(id: "a", isAnchor: true, settings: ["Temperature": .number(5950), "Tint": .number(5)],
                              meta: PhotoMeta(model: "Canon EOS R8", time: 0), features: feat)
        let target = JobPhoto(id: "t", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R8", time: 5), features: feat)
        let r = Propagator(settings: EngineSettings(), library: .defaults)
            .run(job: Job(photos: [anchor, target])) { _ in throw ImageLoaderError.unsupported("") }
        let t = r.results[0]
        XCTAssertTrue(t.calibrated)
        XCTAssertFalse(t.otherCamera)
        XCTAssertEqual(t.settings["Temperature"]?.number, 5950)
        XCTAssertEqual(t.settings["Tint"]?.number, 5)
        XCTAssertEqual(t.settings["RedHue"]?.number, 2)
        XCTAssertEqual(t.settings["RedSaturation"]?.number, -3)
        // A âncora da R8 também recebe o painel (só ele).
        XCTAssertEqual(r.anchorUpdates.count, 1)
        XCTAssertEqual(Set(r.anchorUpdates[0].settings.keys), ["RedHue", "RedSaturation"])
        XCTAssertEqual(r.anchorUpdates[0].settings["RedHue"]?.number, 2)
    }

    // Âncora da R8 já calibrada (rodada anterior): não soma de novo, nem na foto nem na âncora.
    func testCalibratedAnchorIsNotCalibratedTwice() {
        let feat = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: 0.2, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
        let anchor = JobPhoto(id: "a", isAnchor: true, settings: ["Temperature": .number(5950), "Tint": .number(5),
                                                                   "RedHue": .number(2), "RedSaturation": .number(-3)],
                              meta: PhotoMeta(model: "Canon EOS R8", time: 0), features: feat)
        let target = JobPhoto(id: "t", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R8", time: 5), features: feat)
        let r = Propagator(settings: EngineSettings(), library: .defaults)
            .run(job: Job(photos: [anchor, target])) { _ in throw ImageLoaderError.unsupported("") }
        XCTAssertEqual(r.results[0].settings["RedHue"]?.number, 2)
        XCTAssertEqual(r.results[0].settings["RedSaturation"]?.number, -3)
        XCTAssertTrue(r.anchorUpdates.isEmpty)
    }

    // R8 copiando âncora da R: a correção da âncora vai relativa ao As Shot de cada câmera.
    func testOtherCameraTransfersWhiteBalanceRelativeToAsShot() {
        let feat = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: 0.2, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
        // Âncora da R: As Shot 5700/+14, editada para 6000/+16.
        let anchor = JobPhoto(id: "a", isAnchor: true, settings: ["Temperature": .number(6000), "Tint": .number(16)],
                              whiteBalance: "Custom", temperature: 6000, tint: 16,
                              meta: PhotoMeta(model: "Canon EOS R", time: 0), features: feat)
        let rAsShot = JobPhoto(id: "r", isAnchor: false, whiteBalance: "As Shot", temperature: 5700, tint: 14,
                               meta: PhotoMeta(model: "Canon EOS R", time: 30), features: feat)
        // Foto da R8 já propagada antes (não está em As Shot); outra R8 do dia mostra o As Shot 5950/+5.
        let target = JobPhoto(id: "t", isAnchor: false, whiteBalance: "Custom", temperature: 5000, tint: 0,
                              meta: PhotoMeta(model: "Canon EOS R8", time: 10), features: feat)
        let r8AsShot = JobPhoto(id: "n", isAnchor: false, whiteBalance: "As Shot", temperature: 5950, tint: 5,
                                meta: PhotoMeta(model: "Canon EOS R8", time: 3000), features: feat)
        let r = Propagator(settings: EngineSettings(), library: .defaults)
            .run(job: Job(photos: [anchor, rAsShot, target, r8AsShot])) { _ in throw ImageLoaderError.unsupported("") }
        let t = r.results.first { $0.id == "t" }!
        XCTAssertEqual(t.anchorId, "a")
        XCTAssertTrue(t.otherCamera)
        XCTAssertEqual(t.settings["Tint"]?.number, 7)                          // 5 + (16 − 14)
        XCTAssertEqual(t.settings["Temperature"]?.number ?? 0, 6263, accuracy: 2) // 5950 × 6000/5700
        XCTAssertEqual(t.settings["RedHue"]?.number, 2)
        XCTAssertEqual(r.stats.otherCamera, 2)   // as duas R8 usam a âncora da R
    }

    // Âncora da R8 serve para foto da R: tira o painel da R8 e compensa no sentido contrário.
    func testReferenceCameraFromR8AnchorRemovesPanel() {
        let feat = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: 0.2, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
        let anchor = JobPhoto(id: "a", isAnchor: true, settings: ["Temperature": .number(6000), "Tint": .number(10),
                                                                   "RedHue": .number(2), "RedSaturation": .number(-3)],
                              meta: PhotoMeta(model: "Canon EOS R8", time: 0), features: feat)
        let target = JobPhoto(id: "t", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: 5), features: feat)
        let r = Propagator(settings: EngineSettings(), library: .defaults)
            .run(job: Job(photos: [anchor, target])) { _ in throw ImageLoaderError.unsupported("") }
        let t = r.results[0]
        XCTAssertTrue(t.otherCamera)
        XCTAssertFalse(t.calibrated)
        XCTAssertEqual(t.settings["RedHue"]?.number ?? 0, 0)
        XCTAssertEqual(t.settings["RedSaturation"]?.number ?? 0, 0)
    }

    func testConfigEditsFromPlugin() throws {
        var lib = CameraLibrary.defaults
        // Como o Lua manda: tabela vazia vira [], chaves fora do painel são ignoradas.
        let json = #"{"cameras":[{"model":"Canon EOS R8","adjustments":{"RedHue":4,"RedSaturation":-3,"Temperature":9},"notes":"ajuste à mão"},{"model":"Canon EOS 6D","enabled":false,"adjustments":[]}],"add":["Canon EOS R6"]}"#
        let e = try JSONDecoder().decode(ConfigEdits.self, from: Data(json.utf8))
        e.apply(to: &lib, date: "2026-12-19")
        let r8 = lib.calibration(for: "Canon EOS R8")!
        XCTAssertEqual(r8.adjustments, ["RedHue": 4, "RedSaturation": -3])
        XCTAssertEqual(r8.history.last?.values.adjustments["RedHue"], 2)
        XCTAssertEqual(r8.notes, "ajuste à mão")
        let d6 = lib.calibration(for: "Canon EOS 6D")!
        XCTAssertFalse(d6.enabled)
        XCTAssertTrue(d6.adjustments.isEmpty)
        XCTAssertNotNil(lib.calibration(for: "Canon EOS R6"))
        // Voltar à versão anterior.
        let back = try JSONDecoder().decode(ConfigEdits.self, from: Data(#"{"restore":["Canon EOS R8"]}"#.utf8))
        back.apply(to: &lib, date: "2026-12-19")
        XCTAssertEqual(lib.calibration(for: "Canon EOS R8")!.adjustments["RedHue"], 2)
    }

    func testTrimLetterbox() {
        var px = [UInt8](repeating: 200, count: 160 * 120 * 3)
        for y in 0..<6 { for x in 0..<160 { for c in 0..<3 { px[(y * 160 + x) * 3 + c] = 4; px[((119 - y) * 160 + x) * 3 + c] = 5 } } }
        let t = RGBImage(width: 160, height: 120, pixels: px).trimmingDarkBorders()
        XCTAssertEqual(t.height, 108); XCTAssertEqual(t.width, 160)
        let dark = RGBImage(width: 10, height: 10, pixels: [UInt8](repeating: 3, count: 300)).trimmingDarkBorders()
        XCTAssertEqual(dark.height, 10)
    }

    func testEmbeddedJPEGOffsets() {
        let d = Data([0, 1, 0xFF, 0xD8, 0xFF, 0xE0, 9, 9, 0xFF, 0xD8, 0xFF])
        XCTAssertEqual(EmbeddedJPEG.offsets(in: d, limit: 100, max: 4), [2, 8])
    }

    func testScenesSplitByCameraWhenInterleaved() {
        // Noiva na R e noivo na R8 ao mesmo tempo: cenas separadas, uma sugestão para cada.
        var bride = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: 0.2, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
        var groom = bride; groom.rb = 0.6; groom.logmean = -2.6
        var hist = Array(repeating: 0.0, count: 64); hist[10] = 1; groom.hist = hist
        bride.p50 = -2
        var photos = [JobPhoto]()
        for i in 0..<20 {
            photos.append(JobPhoto(id: "r\(i)", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: Double(i * 30)), features: bride))
            photos.append(JobPhoto(id: "g\(i)", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R8", time: Double(i * 30 + 10)), features: groom))
        }
        let out = Propagator(settings: EngineSettings(), library: .defaults)
            .scenes(job: Job(photos: photos), analyze: { _ in throw ImageLoaderError.unsupported("") }, options: SceneOptions())
        XCTAssertEqual(out.scenes.count, 2)
        XCTAssertEqual(Set(out.scenes.map { $0.camera }), ["Canon EOS R", "Canon EOS R8"])
        XCTAssertEqual(out.suggestedIds.count, 2)
        for s in out.scenes { XCTAssertEqual(s.count, 20); XCTAssertEqual(s.uncovered, 0) }

        // Com uma âncora azul na cena da R, só a R8 continua pedindo sugestão.
        photos[0].isAnchor = true
        let out2 = Propagator(settings: EngineSettings(), library: .defaults)
            .scenes(job: Job(photos: photos), analyze: { _ in throw ImageLoaderError.unsupported("") }, options: SceneOptions())
        XCTAssertEqual(out2.suggestedIds.count, 1)
        XCTAssertTrue(out2.suggestedIds[0].hasPrefix("g"))
    }

    func testSameMomentSameLookNeedsOneSuggestionForBothCameras() {
        // R e R8 no mesmo momento e mesma luz: a sugestão de uma câmera cobre a outra (como no Propagar).
        let look = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: 0.2, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
        var photos = [JobPhoto]()
        for i in 0..<20 {
            photos.append(JobPhoto(id: "r\(i)", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: Double(i * 30)), features: look))
            photos.append(JobPhoto(id: "g\(i)", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R8", time: Double(i * 30 + 10)), features: look))
        }
        let out = Propagator(settings: EngineSettings(), library: .defaults)
            .scenes(job: Job(photos: photos), analyze: { _ in throw ImageLoaderError.unsupported("") }, options: SceneOptions())
        XCTAssertEqual(out.scenes.count, 2)
        XCTAssertEqual(out.suggestedIds.count, 1)
        for s in out.scenes { XCTAssertEqual(s.uncovered, 0) }
    }

    func testSceneCoverageUsesPropagateTimeAndHighConfidence() {
        // Mesma aparência, 40 minutos de sequência: o tempo pesa como no Propagar, então uma âncora só não basta.
        let look = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: 0.2, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
        let photos = (0..<40).map { JobPhoto(id: "r\($0)", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R", time: Double($0 * 60)), features: look) }
        let out = Propagator(settings: EngineSettings(), library: .defaults)
            .scenes(job: Job(photos: photos), analyze: { _ in throw ImageLoaderError.unsupported("") }, options: SceneOptions())
        // Uma âncora no meio não deixa as fotos das pontas (a ~20 min) com confiança alta.
        XCTAssertEqual(out.suggestedIds.count, 1)
        XCTAssertGreaterThan(out.scenes.reduce(0) { $0 + $1.uncovered }, 0)
    }

    func testOldLibraryStillLoads() throws {
        let json = #"{"version":1,"cameras":[{"model":"Canon EOS R8","isReference":false,"temperatureScale":0.97,"tintOffset":-7,"adjustments":{"RedHue":2},"enabled":true,"notes":"","updated":"2026-12-18"}]}"#
        var lib = try JSONDecoder().decode(CameraLibrary.self, from: Data(json.utf8))
        XCTAssertEqual(lib.cameras[0].history.count, 0)
        lib.cameras[0].replaceValues(with: CalibrationValues(temperatureScale: 0.98, tintOffset: -6, adjustments: ["RedHue": 3]), notes: "auto", date: "2026-12-19")
        XCTAssertEqual(lib.cameras[0].history.count, 1)
        XCTAssertEqual(lib.cameras[0].history[0].values.tintOffset, -7)
        XCTAssertEqual(lib.cameras[0].tintOffset, -6)
    }

    func testOldLibraryMigratesToPanelOnly() throws {
        let json = #"{"version":1,"cameras":[{"model":"Canon EOS R8","isReference":false,"temperatureScale":0.97,"tintOffset":-7,"adjustments":{"RedHue":2,"RedSaturation":-3},"enabled":true,"notes":"pares","updated":"2026-12-18"}]}"#
        var lib = try JSONDecoder().decode(CameraLibrary.self, from: Data(json.utf8))
        XCTAssertTrue(lib.migrateToPanelOnly(date: "2026-12-19"))
        let c = lib.cameras[0]
        XCTAssertEqual(c.temperatureScale, 1); XCTAssertEqual(c.tintOffset, 0)
        XCTAssertEqual(c.adjustments["RedHue"], 2); XCTAssertEqual(c.adjustments["RedSaturation"], -3)
        XCTAssertEqual(c.history.last?.values.tintOffset, -7)   // a antiga fica no histórico
        XCTAssertEqual(lib.version, CameraLibrary.currentVersion)
        XCTAssertFalse(lib.migrateToPanelOnly(date: "2026-12-19")) // não migra duas vezes
    }

    func testHistoryDateAndOldFormat() throws {
        let json = #"{"date":"2026-12-18T21-40-05Z","catalog":"/x/Temporary.lrcat","stats":{"targets":10,"alta":8},"cameras":[],"warnings":[],"errors":0}"#
        let e = try JSONDecoder().decode(HistoryEntry.self, from: Data(json.utf8))
        XCTAssertEqual(e.stats.targets, 10)
        XCTAssertEqual(e.stats.media, 0)
        XCTAssertEqual(e.parsedDate?.timeIntervalSince1970 ?? 0, 1797630005, accuracy: 1)
    }
}
