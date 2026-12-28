// Transforma uma página HTML em PNG. uso: foto <pagina.html> <pasta que ela pode ler> <largura> <altura> <saida.png> [escala]
import AppKit
import WebKit
let a = CommandLine.arguments
let (w, h) = (Int(a[3])!, Int(a[4])!), escala = a.count > 6 ? Int(a[6])! : 2
NSApplication.shared.setActivationPolicy(.prohibited)
Task { @MainActor in
    let v = WKWebView(frame: NSRect(x: 0, y: 0, width: w * escala, height: h * escala))
    let jan = NSWindow(contentRect: v.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    jan.contentView = v
    let tela = jan.backingScaleFactor
    v.pageZoom = CGFloat(escala) / tela
    v.loadFileURL(URL(fileURLWithPath: a[1]), allowingReadAccessTo: URL(fileURLWithPath: a[2]))
    repeat { try await Task.sleep(nanoseconds: 300_000_000) } while v.isLoading
    _ = try await v.callAsyncJavaScript("await Promise.all([...document.fonts].map(f => f.load())); await Promise.all([...document.images].map(i => i.decode())); return 1", contentWorld: .page)
    let c = WKSnapshotConfiguration()
    c.rect = CGRect(x: 0, y: 0, width: CGFloat(w * escala) / tela, height: CGFloat(h * escala) / tela)
    let img = try await v.takeSnapshot(configuration: c)
    let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    let ctx = CGContext(data: nil, width: w * escala, height: h * escala, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w * escala, height: h * escala))
    try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[5]))
    exit(0)
}
NSApplication.shared.run()
