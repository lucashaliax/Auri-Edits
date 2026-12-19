import XCTest
@testable import AuriCore

final class AuriCoreTests: XCTestCase {
    func testExactCameraMatch() {
        let lib = CameraLibrary.defaults
        XCTAssertTrue(lib.calibration(for: "Canon EOS R")!.isReference)
        XCTAssertEqual(lib.calibration(for: "Canon EOS R8")!.tintOffset, -7)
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

    func testR8GetsCalibration() {
        let feat = Features(logmean: -2, p5: -5, p50: -2, p95: 0, clip: 0, rb: 0.2, gm: 0, hist: Array(repeating: 1.0 / 64, count: 64), grid: Array(repeating: -2, count: 16))
        let anchor = JobPhoto(id: "a", isAnchor: true, settings: ["Temperature": .number(6000), "Tint": .number(10)],
                              meta: PhotoMeta(model: "Canon EOS R8", time: 0), features: feat)
        let target = JobPhoto(id: "t", isAnchor: false, meta: PhotoMeta(model: "Canon EOS R8", time: 5), features: feat)
        let r = Propagator(settings: EngineSettings(), library: .defaults)
            .run(job: Job(photos: [anchor, target])) { _ in throw ImageLoaderError.unsupported("") }
        let t = r.results[0]
        XCTAssertTrue(t.calibrated)
        XCTAssertEqual(t.settings["Tint"]?.number, 3)
        XCTAssertEqual(t.settings["RedHue"]?.number, 2)
        XCTAssertEqual(t.settings["Temperature"]?.number, 5820)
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

    // MARK: - Calibração

    /// Imagem sintética: metade branca (neutra clara), um quarto pele, um quarto cinza escuro.
    func synthetic(whiteA: Double, whiteB: Double, skinHueShift: Double, skinChroma: Double = 28) -> RGBImage {
        let w = 40, h = 40
        var px = [UInt8]()
        let skinH = (52.0 + skinHueShift) * .pi / 180
        for y in 0..<h { for x in 0..<w {
            // brilho variando um pouco, como numa foto (evita erro de arredondamento de 8 bits)
            let v = Double((x * 7 + y * 3) % 23) / 22 - 0.5
            let c: (UInt8, UInt8, UInt8)
            if y < h / 2 { c = ColorMath.rgb(85 + 10 * v, whiteA, whiteB) }
            else if y < 3 * h / 4 { c = ColorMath.rgb(65 + 16 * v, skinChroma * cos(skinH) + whiteA, skinChroma * sin(skinH) + whiteB) }
            else { c = ColorMath.rgb(30 + 10 * v, whiteA * 0.4, whiteB * 0.4) }
            px += [c.0, c.1, c.2]
        } }
        return RGBImage(width: w, height: h, pixels: px)
    }

    func testCalibrationEstimateLikeR8() {
        let ref = synthetic(whiteA: 0, whiteB: 2, skinHueShift: 0)
        let new = synthetic(whiteA: 1.8, whiteB: 0.9, skinHueShift: -4)
        let m = PairMeasurement.measure(ref: ref, new: new)
        XCTAssertTrue(m.usableWhites && m.usableWarm)
        XCTAssertEqual(m.deltaA, 1.8, accuracy: 0.4)
        XCTAssertEqual(m.deltaB, -1.1, accuracy: 0.4)
        XCTAssertEqual(m.deltaHue, -4, accuracy: 1.2)
        let e = CalibrationEstimator.estimate(applied: .zero, pairs: [m, m, m])!
        XCTAssertEqual(e.proposed.tintOffset, -7, accuracy: 2)
        XCTAssertEqual(e.proposed.temperatureScale, 1.04, accuracy: 0.02)
        XCTAssertEqual(e.proposed.adjustment("RedHue"), 6, accuracy: 2)
        XCTAssertFalse(e.withinTolerance)
        XCTAssertEqual(e.quality, .boa)

        // Simulando a correção na imagem da câmera nova, a diferença some.
        let fixed = CalibrationPreview.simulate(new, from: .zero, to: e.proposed)
        let m2 = PairMeasurement.measure(ref: ref, new: fixed)
        XCTAssertEqual(m2.deltaA, 0, accuracy: 0.5)
        XCTAssertEqual(m2.deltaB, 0, accuracy: 0.5)
        XCTAssertEqual(m2.deltaHue, 0, accuracy: 1.5)
        // Rodada seguinte, já com os valores aplicados: pede só um retoque.
        let e2 = CalibrationEstimator.estimate(applied: e.proposed, pairs: [m2])!
        XCTAssertEqual(e2.proposed.tintOffset, e.proposed.tintOffset, accuracy: 2)
        XCTAssertEqual(e2.quality, .fraca) // um par só
    }

    func testIdenticalCamerasNeedNothing() {
        let img = synthetic(whiteA: 0.5, whiteB: 3, skinHueShift: 0)
        let e = CalibrationEstimator.estimate(applied: .zero, pairs: [PairMeasurement.measure(ref: img, new: img)])!
        XCTAssertTrue(e.withinTolerance)
        XCTAssertEqual(e.proposed.tintOffset, 0)
        XCTAssertEqual(e.proposed.temperatureScale, 1)
    }

    func testRoundFileFromLua() throws {
        let json = """
        {"version":1,"model":"Canon EOS R6","reference":"Canon EOS R","round":2,"date":"2026-12-19T10:00:00",
         "applied":{"temperatureScale":1.02,"tintOffset":-3,"adjustments":[]},
         "pairs":[{"ref":{"name":"EOSR1.CR3","render":"EOSR1.jpg"},"new":{"name":"IMG1.CR3","render":"IMG1.jpg"},"seconds":4}]}
        """
        let r = try JSONDecoder().decode(CalibrationRound.self, from: Data(json.utf8))
        XCTAssertEqual(r.applied.tintOffset, -3)
        XCTAssertTrue(r.applied.adjustments.isEmpty)
        XCTAssertEqual(r.pairs.count, 1)
        XCTAssertEqual(AuriPaths.safeName("Canon EOS R6 Mark II"), "Canon-EOS-R6-Mark-II")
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

    func testPairFinderPicksSimultaneousShotsFromDifferentMoments() {
        var photos = [PairPhoto]()
        for i in 0..<20 {
            let t = Double(i) * 60
            photos.append(PairPhoto(photo: JobPhoto(id: "r\(i)", name: "EOSR\(i)", isAnchor: false), meta: PhotoMeta(model: "Canon EOS R", time: t), features: nil))
            photos.append(PairPhoto(photo: JobPhoto(id: "n\(i)", name: "IMG\(i)", isAnchor: false), meta: PhotoMeta(model: "Canon EOS R6", time: t + 5), features: nil))
        }
        photos.append(PairPhoto(photo: JobPhoto(id: "far", isAnchor: false), meta: PhotoMeta(model: "Canon EOS R6", time: 5000), features: nil))
        let pairs = PairFinder.find(photos: photos, reference: "Canon EOS R", model: "Canon EOS R6", maxPairs: 6, minGapSeconds: 90)
        XCTAssertEqual(pairs.count, 6)
        XCTAssertFalse(pairs.contains { $0.newId == "far" })
        XCTAssertTrue(pairs.allSatisfy { $0.seconds == 5 })
    }
}

final class HistoryTests: XCTestCase {
    func testHistoryDateAndOldFormat() throws {
        let json = #"{"date":"2026-12-18T21-40-05Z","catalog":"/x/Temporary.lrcat","stats":{"targets":10,"alta":8},"cameras":[],"warnings":[],"errors":0}"#
        let e = try JSONDecoder().decode(HistoryEntry.self, from: Data(json.utf8))
        XCTAssertEqual(e.stats.targets, 10)
        XCTAssertEqual(e.stats.media, 0)
        XCTAssertEqual(e.parsedDate?.timeIntervalSince1970 ?? 0, 1797630005, accuracy: 1)
    }
}
