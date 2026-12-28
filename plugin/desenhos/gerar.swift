// Transforma as peças das páginas de telas.py em imagens: nome.png e nome@2x.png (tela Retina).
// uso: gerar <pasta das páginas> <pasta img>   (chamado por gerar.sh)
import AppKit
import WebKit

let paginas = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let saida = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

func gravar(_ cg: CGImage, _ w: Int, _ h: Int, _ url: URL) {
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    let r = NSBitmapImageRep(cgImage: c.makeImage()!)
    try! r.representation(using: .png, properties: [:])!.write(to: url)
}

// Barra de progresso: só a parte cheia (o trilho fica no fundo). cheia = fotos marcadas; barra e vaivém = trabalhando.
func faixa(_ pasta: URL, _ nome: String, _ x: CGFloat, _ larg: CGFloat, _ cor: UInt32) {
    for e in [1, 2] {
        let c = CGContext(data: nil, width: 332 * e, height: 4 * e, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(srgbRed: CGFloat(cor >> 16) / 255, green: CGFloat(cor >> 8 & 255) / 255, blue: CGFloat(cor & 255) / 255, alpha: 1))
        c.fill(CGRect(x: x * CGFloat(e), y: 0, width: larg * CGFloat(e), height: CGFloat(4 * e)))
        gravar(c.makeImage()!, 332 * e, 4 * e, pasta.appendingPathComponent(nome + (e == 2 ? "@2x" : "") + ".png"))
    }
}

@MainActor func rodar() async throws {
    let raiz = paginas.deletingLastPathComponent().deletingLastPathComponent()
    let v = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 1400))
    v.setValue(false, forKey: "drawsBackground")
    let jan = NSWindow(contentRect: v.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    jan.contentView = v
    let tela = jan.backingScaleFactor
    var medidas = [String: [String]]()   // idioma -> onde está cada texto e botão
    for (tema, claro, vermelho) in [("claro", UInt32(0x1B1C1D), UInt32(0xC8302A)), ("grafite", 0xEFECE5, 0xE8483D)] {
      for lingua in ["", "pt", "en"] {   // "" = o que não tem texto
        let pasta = saida.appendingPathComponent(tema + (lingua.isEmpty ? "" : "/" + lingua), isDirectory: true)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        if lingua.isEmpty {
            for i in 0...50 {
                faixa(pasta, String(format: "cheia%02d", i), 0, 332 * CGFloat(i) / 50, claro)
                faixa(pasta, String(format: "barra%02d", i), 0, 332 * CGFloat(i) / 50, vermelho)
            }
            for i in 0..<24 { faixa(pasta, String(format: "vaivem%02d", i), (332 - 80) * (1 - cos(CGFloat(i) / 24 * 2 * .pi)) / 2, 80, vermelho) }
        }
        v.pageZoom = 1
        v.loadFileURL(paginas.appendingPathComponent("_\(tema)\(lingua.isEmpty ? "" : "-" + lingua).html"), allowingReadAccessTo: raiz)
        repeat { try await Task.sleep(nanoseconds: 200_000_000) } while v.isLoading
        _ = try await v.callAsyncJavaScript("await Promise.all([...document.fonts].map(f => f.load())); await document.fonts.ready; return 1", contentWorld: .page)
        let nomes = try await v.evaluateJavaScript("[...document.querySelectorAll('.peca')].map(p => [p.dataset.peca, +p.dataset.w, +p.dataset.h])") as! [[Any]]
        for escala in [1, 2] {
            v.pageZoom = CGFloat(escala) / tela
            for n in nomes {
                let (nome, w, h) = (n[0] as! String, n[1] as! Int, n[2] as! Int)
                _ = try await v.callAsyncJavaScript("document.querySelectorAll('.peca').forEach(p => p.style.display = p.dataset.peca === nome ? 'block' : 'none'); await new Promise(r => setTimeout(r, 15)); return 1", arguments: ["nome": nome], contentWorld: .page)
                let c = WKSnapshotConfiguration()
                c.rect = CGRect(x: 0, y: 0, width: CGFloat(w * escala) / tela, height: CGFloat(h * escala) / tela)
                let img = try await v.takeSnapshot(configuration: c)
                gravar(img.cgImage(forProposedRect: nil, context: nil, hints: nil)!, w * escala, h * escala,
                       pasta.appendingPathComponent(nome + (escala == 2 ? "@2x" : "") + ".png"))
            }
        }
        if tema == "grafite" && !lingua.isEmpty {   // onde estão os textos que o Lightroom escreve (em pontos, dentro de cada peça)
            v.pageZoom = 1
            let m = try await v.evaluateJavaScript("""
            [...document.querySelectorAll('.peca')].map(p => { document.querySelectorAll('.peca').forEach(q => q.style.display = q === p ? 'block' : 'none');
              const larga = [...p.querySelectorAll('[data-cabe]')].filter(e => e.getBoundingClientRect().width > +e.dataset.cabe).map(e => 'NÃO CABE no botão: ' + e.textContent)
                .concat([...p.querySelectorAll('h1')].filter(e => e.scrollWidth > 332).map(e => 'NÃO CABE o título: ' + e.textContent))
                .concat([...p.querySelectorAll('.c')].filter(e => e.getBoundingClientRect().bottom > 500).map(e => 'PASSA DO RODAPÉ: ' + p.dataset.peca + ' ' + e.getBoundingClientRect().bottom));
              return larga.concat([...p.querySelectorAll('[data-m]')].map(e => { const r = e.getBoundingClientRect(), s = getComputedStyle(e);
                return [p.dataset.peca, e.dataset.m, r.x.toFixed(1), r.y.toFixed(1), r.width.toFixed(1), r.height.toFixed(1), s.fontSize, s.lineHeight].join('  ') })).join('\\n') }).filter(x => x).join('\\n')
            """) as! String
            medidas[lingua] = m.components(separatedBy: "\n")
        }
      }
    }
    // As áreas de clique são as mesmas nos dois idiomas: os botões e linhas têm que cair no mesmo lugar.
    print(medidas["pt"]!.joined(separator: "\n"))
    let fora = zip(medidas["pt"]!, medidas["en"]!).filter { $0 != $1 && !$0.contains("  projeto  ") }
    if !fora.isEmpty || (medidas["pt"]! + medidas["en"]!).contains(where: { $0.contains("NÃO CABE") || $0.contains("PASSA DO") }) {
        for (a, b) in fora { print("DIFERENTE pt:", a, "| en:", b) }
        for l in medidas["en"]! where l.contains("NÃO CABE") || l.contains("PASSA DO") { print("en:", l) }
        print("erro: corrigir os textos em telas.py ou ingles.py"); exit(1)
    }
    print("escala da tela", tela)
}
Task { @MainActor in
    do { try await rodar(); exit(0) } catch { print("erro:", error); exit(1) }
}
app.run()
