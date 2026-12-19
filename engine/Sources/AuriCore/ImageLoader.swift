import Foundation
#if canImport(ImageIO)
import ImageIO
import CoreGraphics
#endif

public enum ImageLoaderError: Error, CustomStringConvertible {
    case unreadable(String)
    case noMetadata(String)
    case unsupported(String)

    public var description: String {
        switch self {
        case .unreadable(let p): return "Não consegui abrir o arquivo \(p)"
        case .noMetadata(let p): return "Arquivo sem data de captura: \(p)"
        case .unsupported(let p): return "Formato não suportado neste sistema: \(p)"
        }
    }
}

public enum ImageLoader {
    /// Lado maior da miniatura extraída do arquivo.
    public static let thumbnailSize = 256

    /// Mede uma foto a partir do arquivo original. No Mac usa a prévia embutida no RAW
    /// (rápido e sem passar pelas edições do Lightroom, então mostra a cor da cena).
    public static func analyze(_ photo: JobPhoto) throws -> (PhotoMeta, Features) {
        guard let path = photo.path else { throw ImageLoaderError.unreadable(photo.displayName) }
        if path.lowercased().hasSuffix(".ppm") { return try analyzePPM(path: path, photo: photo) }
        #if canImport(ImageIO)
        return try analyzeImageIO(path: path)
        #else
        throw ImageLoaderError.unsupported(path)
        #endif
    }

    /// Só os dados de captura (EXIF), sem decodificar a imagem.
    public static func readMeta(path: String) throws -> PhotoMeta {
        #if canImport(ImageIO)
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { throw ImageLoaderError.unreadable(path) }
        return try meta(source: src, path: path)
        #else
        throw ImageLoaderError.unsupported(path)
        #endif
    }

    /// Medidas tiradas de uma renderização JPEG feita pelo Lightroom.
    public static func renderFeatures(renderPath: String) throws -> Features {
        #if canImport(ImageIO)
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: renderPath) as CFURL, nil) else { throw ImageLoaderError.unreadable(renderPath) }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { throw ImageLoaderError.unreadable(renderPath) }
        return FeatureExtractor.compute(try rgb(from: cg, path: renderPath))
        #else
        throw ImageLoaderError.unsupported(renderPath)
        #endif
    }

    /// Imagem em RGB (sRGB), reduzida para o lado maior `maxSide`. Usada pelo app na calibração.
    public static func loadRGB(path: String, maxSide: Int = 900) throws -> RGBImage {
        if path.lowercased().hasSuffix(".ppm") { return try readPPM(path: path) }
        #if canImport(ImageIO)
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { throw ImageLoaderError.unreadable(path) }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { throw ImageLoaderError.unreadable(path) }
        return try rgb(from: cg, path: path)
        #else
        throw ImageLoaderError.unsupported(path)
        #endif
    }

    #if canImport(ImageIO)
    /// Converte de volta para CGImage (para mostrar na tela).
    public static func cgImage(_ img: RGBImage) -> CGImage? {
        var rgba = [UInt8](repeating: 255, count: img.width * img.height * 4)
        for i in 0..<(img.width * img.height) {
            rgba[i * 4] = img.pixels[i * 3]; rgba[i * 4 + 1] = img.pixels[i * 3 + 1]; rgba[i * 4 + 2] = img.pixels[i * 3 + 2]
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(rgba) as CFData) else { return nil }
        return CGImage(width: img.width, height: img.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: img.width * 4,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static func meta(source src: CGImageSource, path: String) throws -> PhotoMeta {
        let props = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]) ?? [:]
        let exif = (props[kCGImagePropertyExifDictionary] as? [CFString: Any]) ?? [:]
        let tiff = (props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]) ?? [:]
        let model = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespaces) ?? "Desconhecida"
        let dateStr = (exif[kCGImagePropertyExifDateTimeOriginal] as? String) ?? (tiff[kCGImagePropertyTIFFDateTime] as? String)
        let subsec = exif[kCGImagePropertyExifSubsecTimeOriginal] as? String
        guard let ds = dateStr, let time = PhotoMeta.parseExifDate(ds, subsec: subsec) else { throw ImageLoaderError.noMetadata(path) }
        let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.doubleValue
        let shutter = (exif[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue
        let fnum = (exif[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue
        let flash = (exif[kCGImagePropertyExifFlash] as? NSNumber)?.intValue
        return PhotoMeta(model: model, time: time, iso: iso, shutter: shutter, fNumber: fnum, flash: flash)
    }

    static func analyzeImageIO(path: String) throws -> (PhotoMeta, Features) {
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { throw ImageLoaderError.unreadable(path) }
        let m = try meta(source: src, path: path)
        let cg = try previewImage(path: path, source: src)
        return (m, FeatureExtractor.compute(try rgb(from: cg, path: path).trimmingDarkBorders()))
    }

    /// Prévia JPEG embutida no RAW. A miniatura pequena (160 px) dos Canon tem faixas pretas,
    /// então procura a prévia média (~1600 px) ou a grande e reduz na decodificação.
    static func previewImage(path: String, source: CGImageSource) throws -> CGImage {
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        if let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .alwaysMapped) {
            var best: (Int, CGImageSource)?
            for start in EmbeddedJPEG.offsets(in: data, limit: 16_000_000, max: 4) {
                let slice = data.subdata(in: start..<min(data.count, start + 16_000_000)) as CFData
                guard let js = CGImageSourceCreateWithData(slice, nil),
                      let props = CGImageSourceCopyPropertiesAtIndex(js, 0, nil) as? [CFString: Any],
                      let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
                      let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue else { continue }
                let side = max(w, h)
                if side < 400 { continue }
                // a menor entre as que têm pelo menos 1000 px; senão a maior
                if let b = best {
                    let better = (side >= 1000 && (b.0 < 1000 || side < b.0)) || (b.0 < 1000 && side > b.0)
                    if better { best = (side, js) }
                } else { best = (side, js) }
            }
            if let b = best, let cg = CGImageSourceCreateThumbnailAtIndex(b.1, 0, thumbOpts as CFDictionary) { return cg }
        }
        // Outros formatos (JPEG, HEIC, DNG...): o próprio ImageIO reduz.
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOpts as CFDictionary) else { throw ImageLoaderError.unreadable(path) }
        return cg
    }

    static func rgb(from cg: CGImage, path: String) throws -> RGBImage {
        let w = cg.width, h = cg.height
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { throw ImageLoaderError.unreadable(path) }
        let drawn: Bool = rgba.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { throw ImageLoaderError.unreadable(path) }
        var rgb = [UInt8](repeating: 0, count: w * h * 3)
        for i in 0..<(w * h) { rgb[i * 3] = rgba[i * 4]; rgb[i * 3 + 1] = rgba[i * 4 + 1]; rgb[i * 3 + 2] = rgba[i * 4 + 2] }
        return RGBImage(width: w, height: h, pixels: rgb)
    }
    #endif

    /// PPM (P6) para testes fora do Mac; os dados de captura vêm do próprio job.
    static func analyzePPM(path: String, photo: JobPhoto) throws -> (PhotoMeta, Features) {
        let meta = photo.meta ?? PhotoMeta(model: "PPM", time: 0)
        return (meta, FeatureExtractor.compute(try readPPM(path: path)))
    }

    static func readPPM(path: String) throws -> RGBImage {
        guard let data = FileManager.default.contents(atPath: path) else { throw ImageLoaderError.unreadable(path) }
        let bytes = [UInt8](data)
        var idx = 0, fields = [String]()
        while fields.count < 4 && idx < bytes.count {
            while idx < bytes.count, bytes[idx] == 0x23 { while idx < bytes.count, bytes[idx] != 0x0A { idx += 1 } } // comentário
            while idx < bytes.count, [0x20, 0x0A, 0x0D, 0x09].contains(bytes[idx]) { idx += 1 }
            var tok = ""
            while idx < bytes.count, ![0x20, 0x0A, 0x0D, 0x09].contains(bytes[idx]) { tok.append(Character(UnicodeScalar(bytes[idx]))); idx += 1 }
            if !tok.isEmpty { fields.append(tok) }
        }
        idx += 1
        guard fields.count == 4, fields[0] == "P6", let w = Int(fields[1]), let h = Int(fields[2]), bytes.count >= idx + w * h * 3 else {
            throw ImageLoaderError.unreadable(path)
        }
        return RGBImage(width: w, height: h, pixels: Array(bytes[idx..<(idx + w * h * 3)]))
    }
}

/// Encontra o início de JPEGs embutidos (marcador FF D8 FF) num arquivo RAW.
public enum EmbeddedJPEG {
    public static func offsets(in data: Data, limit: Int, max count: Int) -> [Int] {
        var out = [Int]()
        let n = min(data.count, limit)
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let p = raw.bindMemory(to: UInt8.self).baseAddress, n >= 3 else { return }
            var i = 0
            while i < n - 2 && out.count < count {
                if p[i] == 0xFF && p[i + 1] == 0xD8 && p[i + 2] == 0xFF { out.append(i); i += 3 } else { i += 1 }
            }
        }
        return out
    }
}

extension RGBImage {
    /// Tira faixas quase pretas nas bordas (miniaturas com letterbox).
    public func trimmingDarkBorders(threshold: UInt8 = 12) -> RGBImage {
        func rowDark(_ y: Int) -> Bool {
            var i = y * width * 3
            for _ in 0..<(width * 3) { if pixels[i] > threshold { return false }; i += 1 }
            return true
        }
        func colDark(_ x: Int, _ y0: Int, _ y1: Int) -> Bool {
            for y in y0..<y1 { let i = (y * width + x) * 3; if pixels[i] > threshold || pixels[i + 1] > threshold || pixels[i + 2] > threshold { return false } }
            return true
        }
        var top = 0, bottom = height
        while top < height / 4 && rowDark(top) { top += 1 }
        while bottom > height * 3 / 4 && rowDark(bottom - 1) { bottom -= 1 }
        var left = 0, right = width
        while left < width / 4 && colDark(left, top, bottom) { left += 1 }
        while right > width * 3 / 4 && colDark(right - 1, top, bottom) { right -= 1 }
        // Uma foto escura de verdade não tem só bordas pretas: só corta faixas finas.
        if top == 0 && bottom == height && left == 0 && right == width { return self }
        if top > height / 10 || height - bottom > height / 10 || left > width / 10 || width - right > width / 10 { return self }
        var out = [UInt8](); out.reserveCapacity((right - left) * (bottom - top) * 3)
        for y in top..<bottom { let a = (y * width + left) * 3, b = (y * width + right) * 3; out.append(contentsOf: pixels[a..<b]) }
        return RGBImage(width: right - left, height: bottom - top, pixels: out)
    }
}
