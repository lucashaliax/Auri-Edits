// Desenha as imagens da janela do Auri Edits (estilo do Select) em AuriEdits.lrplugin/img.
// Rodar só quando mudar cor, tamanho ou ícone:  swift plugin/desenhos.swift plugin/AuriEdits.lrplugin/img
// Cada imagem sai em dois tamanhos: nome.png e nome@2x.png (tela Retina).
import AppKit

let pasta = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try! FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)

func cor(_ hex: String) -> NSColor {
    let v = Int(hex, radix: 16)!
    return NSColor(srgbRed: CGFloat(v >> 16) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}
let janela = "3a3a39", trilho = "2b2b2a", escolhido = "62625f", caixa = "50504e", linha = "565653"
let texto = "f4f2ed", texto2 = "c6c4be", escuro = "222221", azul = "4c9dff", verde = "6cc070", amarelo = "f2bd57"

func salvar(_ nome: String, _ w: CGFloat, _ h: CGFloat, _ desenhar: () -> Void) {
    for escala in [1, 2] {
        let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w) * escala, pixelsHigh: Int(h) * escala, bitsPerSample: 8,
                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            .retagging(with: .sRGB)!
        r.size = NSSize(width: w, height: h)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
        desenhar()
        NSGraphicsContext.restoreGraphicsState()
        try! r.representation(using: .png, properties: [:])!.write(to: pasta.appendingPathComponent(nome + (escala == 2 ? "@2x" : "") + ".png"))
    }
}
func bloco(_ x: CGFloat, _ w: CGFloat, _ h: CGFloat, _ raio: CGFloat, _ c: String) {
    cor(c).setFill(); NSBezierPath(roundedRect: NSRect(x: x, y: 0, width: w, height: h), xRadius: raio, yRadius: raio).fill()
}
func bloco(_ nome: String, _ w: CGFloat, _ h: CGFloat, _ raio: CGFloat, _ c: String, borda: String? = nil) {
    salvar(nome, w, h) {
        bloco(0, w, h, raio, c)
        if let b = borda {
            cor(b).setStroke()
            NSBezierPath(roundedRect: NSRect(x: 0.5, y: 0.5, width: w - 1, height: h - 1), xRadius: raio - 0.5, yRadius: raio - 0.5).stroke()
        }
    }
}

bloco("fundo", 372, 676, 0, janela)
bloco("passos", 348, 62, 11, trilho)
bloco("passo", 85, 54, 9, escolhido)
bloco("seletor", 340, 44, 11, trilho)
for (n, w) in [(2, 166), (3, 110), (4, 83)] { bloco("opcao\(n)", CGFloat(w), 36, 8, escolhido) }
bloco("caixa", 340, 90, 11, caixa)
bloco("numero", 165, 84, 11, caixa)
bloco("botao", 340, 42, 9, texto)
bloco("botao2", 340, 42, 9, caixa, borda: linha)
bloco("ajustes", 38, 38, 9, escolhido)
bloco("linha", 340, 1, 0, linha)
bloco("linha-toda", 372, 1, 0, linha)

// Barra de progresso: 51 quadros de 0 a 100% e 24 quadros do vaivém (quando não dá para saber quanto falta).
let larg: CGFloat = 340
for i in 0...50 {
    salvar(String(format: "barra%02d", i), larg, 8) {
        bloco(0, larg, 8, 4, trilho)
        if i > 0 { bloco(0, max(8, larg * CGFloat(i) / 50), 8, 4, azul) }
    }
}
for i in 0..<24 {
    salvar(String(format: "vaivem%02d", i), larg, 8) {
        bloco(0, larg, 8, 4, trilho)
        bloco((larg - 90) * (1 - cos(CGFloat(i) / 24 * 2 * .pi)) / 2, 90, 8, 4, azul)
    }
}

// Ícones do Select (docs/guideline-visual.html), mais "propagar".
let icones = [
    "scenes": #"<rect x="2.5" y="2.5" width="15" height="9.5" rx="1.6"/><path d="M4.5 15h11M6.5 17.8h7"/>"#,
    "pen": #"<path d="M3 17l1-4L13.5 3.5l3 3L7 16z"/>"#,
    "propagar": #"<rect x="2" y="6" width="7" height="8" rx="1.5"/><rect x="13.5" y="2.5" width="4.5" height="5" rx="1.2"/><rect x="13.5" y="12.5" width="4.5" height="5" rx="1.2"/><path d="M9 10h2.2M13.5 5h-1c-.8 0-1.3.5-1.3 1.3v7.4c0 .8.5 1.3 1.3 1.3h1"/>"#,
    "eye": #"<path d="M1.5 10C4 6 7 4.5 10 4.5S16 6 18.5 10C16 14 13 15.5 10 15.5S4 14 1.5 10z"/><circle cx="10" cy="10" r="2.5" fill="COR"/>"#,
    "grid": #"<rect x="2.5" y="2.5" width="6" height="6" rx="1.4"/><rect x="11.5" y="2.5" width="6" height="6" rx="1.4"/><rect x="2.5" y="11.5" width="6" height="6" rx="1.4"/><rect x="11.5" y="11.5" width="6" height="6" rx="1.4"/>"#,
    "sun": #"<circle cx="10" cy="10" r="3.5"/><path d="M10 1.8v1.7M10 16.5v1.7M1.8 10h1.7M16.5 10h1.7M4.2 4.2l1.2 1.2M14.6 14.6l1.2 1.2M4.2 15.8l1.2-1.2M14.6 5.4l1.2-1.2"/>"#,
    "ok": #"<path d="M4 10.5l4 4 8-9"/>"#,
    "gear": #"<path d="M3 5.5h7M14 5.5h3M3 14.5h3M10 14.5h7"/><circle cx="12" cy="5.5" r="2"/><circle cx="8" cy="14.5" r="2"/>"#,
    "tag": #"<path d="M2.5 3.5v6.3l7.7 7.7 6.8-6.8L9.3 3H3z"/><path d="M6.3 6.8v.01" stroke-width="2.4"/>"#,
    "right": #"<path d="M8 5.5l4.5 4.5L8 14.5"/>"#,
    "color": #"<path d="M10 2.5a7.5 7.5 0 1 0 0 15c1.7 0 1.5-1.4 1-2.2-.6-1.1.1-2.3 1.5-2.3h2c1.8 0 3-1.2 3-3.2C17.5 5.5 14 2.5 10 2.5z"/><path d="M6.3 9v.01M9 6v.01M13 6.5v.01" stroke-width="2.4"/>"#,
    "clock": #"<circle cx="10" cy="10" r="7.5"/><path d="M10 5.7V10l3 1.8"/>"#,
    "clear": #"<path d="M8 16.5h9M4 12.5l7.5-8.2 5 4.6-6.8 7.6H7.2z"/>"#,
]
func icone(_ nome: String, _ c: String, _ lado: CGFloat = 20, traco: Double = 1.6) {
    let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"20\" height=\"20\" viewBox=\"0 0 20 20\" fill=\"none\" stroke=\"#\(c)\" stroke-width=\"\(traco)\" stroke-linecap=\"round\" stroke-linejoin=\"round\">\(icones[nome]!.replacingOccurrences(of: "COR", with: "#" + c))</svg>"
    NSImage(data: Data(svg.utf8))!.draw(in: NSRect(x: 0, y: 0, width: lado, height: lado))
}
let usos: [(String, String, [String])] = [
    ("claro", texto, ["scenes", "pen", "propagar", "eye", "grid", "sun", "gear"]),
    ("cinza", texto2, ["scenes", "pen", "propagar", "eye", "right", "color", "clock", "clear"]),
    ("escuro", escuro, ["scenes", "grid", "propagar", "eye", "ok"]),
    ("amarelo", amarelo, ["tag", "scenes", "pen"]),
    ("verde", verde, ["ok"]),
]
for (sufixo, c, nomes) in usos { for n in nomes { salvar("\(n)-\(sufixo)", 20, 20) { icone(n, c) } } }

salvar("marca0", 18, 18) {
    cor(texto2).setStroke()
    let p = NSBezierPath(roundedRect: NSRect(x: 0.75, y: 0.75, width: 16.5, height: 16.5), xRadius: 4.5, yRadius: 4.5); p.lineWidth = 1.5; p.stroke()
}
salvar("marca1", 18, 18) {
    bloco(0, 18, 18, 5, texto)
    let t = NSAffineTransform(); t.translateX(by: 2.5, yBy: 2.5); t.concat()
    icone("ok", escuro, 13, traco: 3)
}
