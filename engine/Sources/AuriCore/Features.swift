import Foundation

/// Dados de captura lidos do arquivo (EXIF).
public struct PhotoMeta: Codable, Equatable {
    public var model: String
    /// Segundos desde 1970 (horário da câmera, sem fuso).
    public var time: Double
    public var iso: Double?
    public var shutter: Double?
    public var fNumber: Double?
    public var flash: Int?

    public init(model: String, time: Double, iso: Double? = nil, shutter: Double? = nil, fNumber: Double? = nil, flash: Int? = nil) {
        self.model = model; self.time = time; self.iso = iso; self.shutter = shutter; self.fNumber = fNumber; self.flash = flash
    }

    public var flashFired: Bool { ((flash ?? 0) & 1) == 1 }

    /// "2026:12:18 15:04:05" (+ subsegundos opcionais) para segundos.
    public static func parseExifDate(_ s: String, subsec: String? = nil) -> Double? {
        let parts = s.split(whereSeparator: { $0 == ":" || $0 == " " || $0 == "-" || $0 == "T" }).compactMap { Int($0) }
        guard parts.count >= 6 else { return nil }
        var c = DateComponents()
        c.year = parts[0]; c.month = parts[1]; c.day = parts[2]; c.hour = parts[3]; c.minute = parts[4]; c.second = parts[5]
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let d = cal.date(from: c) else { return nil }
        var t = d.timeIntervalSince1970
        if let ss = subsec, !ss.isEmpty, let v = Double("0." + ss) { t += v }
        return t
    }
}

/// Medidas de cor e luz de uma miniatura, usadas para comparar fotos.
public struct Features: Codable, Equatable {
    /// Brilho médio (log2 da luminância linear), com peso maior no centro.
    public var logmean: Double
    public var p5: Double
    public var p50: Double
    public var p95: Double
    /// Fração de pixels estourados.
    public var clip: Double
    /// log2(R/B) dos tons médios: quente/frio.
    public var rb: Double
    /// log2(G/sqrt(R·B)): verde/magenta.
    public var gm: Double
    /// Histograma de cor 4x4x4 (soma 1).
    public var hist: [Double]
    /// Brilho em grade 4x4.
    public var grid: [Double]

    public init(logmean: Double, p5: Double, p50: Double, p95: Double, clip: Double, rb: Double, gm: Double, hist: [Double], grid: [Double]) {
        self.logmean = logmean; self.p5 = p5; self.p50 = p50; self.p95 = p95; self.clip = clip; self.rb = rb; self.gm = gm; self.hist = hist; self.grid = grid
    }
}

/// Imagem RGB de 8 bits, linha a linha.
public struct RGBImage {
    public var width: Int
    public var height: Int
    public var pixels: [UInt8] // RGBRGB...

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height * 3)
        self.width = width; self.height = height; self.pixels = pixels
    }

    /// Reduz por média de blocos até o lado maior caber em `maxSide`.
    public func downsampled(maxSide: Int) -> RGBImage {
        let longSide = max(width, height)
        if longSide <= maxSide { return self }
        let scale = Double(maxSide) / Double(longSide)
        let nw = max(1, Int((Double(width) * scale).rounded()))
        let nh = max(1, Int((Double(height) * scale).rounded()))
        var out = [UInt8](repeating: 0, count: nw * nh * 3)
        for y in 0..<nh {
            let y0 = y * height / nh, y1 = max(y0 + 1, (y + 1) * height / nh)
            for x in 0..<nw {
                let x0 = x * width / nw, x1 = max(x0 + 1, (x + 1) * width / nw)
                var s = (0, 0, 0), n = 0
                for yy in y0..<y1 {
                    var i = (yy * width + x0) * 3
                    for _ in x0..<x1 {
                        s.0 += Int(pixels[i]); s.1 += Int(pixels[i + 1]); s.2 += Int(pixels[i + 2])
                        i += 3; n += 1
                    }
                }
                let o = (y * nw + x) * 3
                out[o] = UInt8((s.0 + n / 2) / n); out[o + 1] = UInt8((s.1 + n / 2) / n); out[o + 2] = UInt8((s.2 + n / 2) / n)
            }
        }
        return RGBImage(width: nw, height: nh, pixels: out)
    }
}

private let srgbToLinear: [Double] = (0..<256).map { i in
    let c = Double(i) / 255.0
    return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
}

/// Percentil com interpolação linear (igual ao numpy).
func percentile(_ sorted: [Double], _ p: Double) -> Double {
    guard !sorted.isEmpty else { return 0 }
    let pos = p / 100.0 * Double(sorted.count - 1)
    let lo = Int(pos.rounded(.down)), hi = min(lo + 1, sorted.count - 1)
    let f = pos - Double(lo)
    return sorted[lo] * (1 - f) + sorted[hi] * f
}

public enum FeatureExtractor {
    /// Lado maior da miniatura analisada.
    public static let analysisSize = 128

    public static func compute(_ image: RGBImage) -> Features {
        let im = image.downsampled(maxSide: analysisSize)
        let w = im.width, h = im.height, n = w * h
        var Y = [Double](repeating: 0, count: n)
        var lin = [Double](repeating: 0, count: n * 3)
        var hist = [Double](repeating: 0, count: 64)
        var clip = 0
        for i in 0..<n {
            let r8 = im.pixels[i * 3], g8 = im.pixels[i * 3 + 1], b8 = im.pixels[i * 3 + 2]
            let r = srgbToLinear[Int(r8)], g = srgbToLinear[Int(g8)], b = srgbToLinear[Int(b8)]
            lin[i * 3] = r; lin[i * 3 + 1] = g; lin[i * 3 + 2] = b
            Y[i] = 0.2126 * r + 0.7152 * g + 0.0722 * b
            hist[Int(r8 / 64) * 16 + Int(g8 / 64) * 4 + Int(b8 / 64)] += 1
            if max(r8, g8, b8) >= 250 { clip += 1 }
        }
        for k in 0..<64 { hist[k] = (hist[k] / Double(n) * 10000).rounded() / 10000 }

        var logY = [Double](repeating: 0, count: n)
        var wsum = 0.0, lsum = 0.0
        let hh = Double(h) / 2, hw = Double(w) / 2
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                logY[i] = log2(Y[i] + 1e-4)
                let dy = (Double(y) - hh) / hh, dx = (Double(x) - hw) / hw
                let wt = exp(-(dy * dy + dx * dx))
                wsum += wt; lsum += wt * logY[i]
            }
        }

        var mid = [Int]()
        for i in 0..<n where Y[i] > 0.02 && Y[i] < 0.8 { mid.append(i) }
        if mid.count < 20 { mid = Array(0..<n) }
        var rs = 0.0, gs = 0.0, bs = 0.0
        for i in mid { rs += lin[i * 3]; gs += lin[i * 3 + 1]; bs += lin[i * 3 + 2] }
        let m = Double(mid.count)
        let r = rs / m + 1e-6, g = gs / m + 1e-6, b = bs / m + 1e-6

        var grid = [Double]()
        for gy in 0..<4 {
            for gx in 0..<4 {
                let y0 = gy * h / 4, y1 = (gy + 1) * h / 4, x0 = gx * w / 4, x1 = (gx + 1) * w / 4
                var s = 0.0, c = 0
                for y in y0..<max(y1, y0 + 1) where y < h {
                    for x in x0..<max(x1, x0 + 1) where x < w { s += Y[y * w + x]; c += 1 }
                }
                grid.append(log2((c > 0 ? s / Double(c) : 0) + 1e-4))
            }
        }

        let sorted = logY.sorted()
        return Features(logmean: lsum / wsum,
                        p5: percentile(sorted, 5), p50: percentile(sorted, 50), p95: percentile(sorted, 95),
                        clip: Double(clip) / Double(n),
                        rb: log2(r / b), gm: log2(g / (r * b).squareRoot()),
                        hist: hist, grid: grid)
    }
}
