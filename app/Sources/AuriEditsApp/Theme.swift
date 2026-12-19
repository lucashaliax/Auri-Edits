import SwiftUI
import AppKit
import AuriCore

enum Theme {
    /// Terracota quente, como um Portra.
    static let accent = Color(red: 0.80, green: 0.45, blue: 0.30)
    static let cream = Color(red: 0.98, green: 0.93, blue: 0.85)
    static let good = Color(red: 0.25, green: 0.60, blue: 0.35)
    static let warn = Color(red: 0.88, green: 0.62, blue: 0.15)
    static let bad = Color(red: 0.82, green: 0.30, blue: 0.25)
    static let cardRadius: CGFloat = 12
}

// MARK: - Formatação

enum Fmt {
    static let br = Locale(identifier: "pt_BR")

    static func number(_ x: Double, decimals: Int = 0, signed: Bool = false) -> String {
        let f = NumberFormatter()
        f.locale = br
        f.numberStyle = .decimal
        f.minimumFractionDigits = decimals
        f.maximumFractionDigits = decimals
        if signed { f.positivePrefix = "+" }
        f.negativePrefix = "−"
        let v = abs(x) < 0.5 * pow(10, -Double(decimals)) ? 0 : x
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }

    static func int(_ n: Int) -> String { number(Double(n)) }

    static func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(int(n)) \(n == 1 ? one : many)" }

    /// Escala de temperatura como porcentagem: 1,04 → "+4%".
    static func tempPercent(_ scale: Double) -> String {
        let p = (scale - 1) * 100
        return abs(p) < 0.05 ? "0%" : number(p, decimals: abs(p.rounded() - p) > 0.05 ? 1 : 0, signed: true) + "%"
    }

    static func tempWords(_ scale: Double) -> String {
        if abs(scale - 1) < 0.0005 { return "sem mudança" }
        return scale > 1 ? "mais quente" : "mais fria"
    }

    static func tintWords(_ t: Double) -> String {
        if t == 0 { return "sem mudança" }
        return t > 0 ? "mais magenta" : "mais verde"
    }

    static func date(_ d: Date?) -> String {
        guard let d else { return "—" }
        let f = DateFormatter()
        f.locale = br
        f.dateFormat = "d MMM yyyy, HH:mm"
        return f.string(from: d)
    }

    /// "2026-12-18" → "18 dez 2026".
    static func day(_ s: String) -> String {
        let p = DateFormatter()
        p.locale = Locale(identifier: "en_US_POSIX")
        p.dateFormat = "yyyy-MM-dd"
        guard let d = p.date(from: String(s.prefix(10))) else { return s.isEmpty ? "—" : s }
        let f = DateFormatter()
        f.locale = br
        f.dateFormat = "d MMM yyyy"
        return f.string(from: d)
    }

    static func shortModel(_ m: String) -> String { m.hasPrefix("Canon ") ? String(m.dropFirst(6)) : m }

    static func catalogName(_ path: String?) -> String {
        guard let p = path, !p.isEmpty else { return "Catálogo desconhecido" }
        return URL(fileURLWithPath: p).deletingPathExtension().lastPathComponent
    }

    /// Nomes dos ajustes do painel Calibração do Lightroom.
    static func panelName(_ key: String) -> String {
        switch key {
        case "ShadowTint": return "Sombras (matiz)"
        case "RedHue": return "Primária Vermelha · Matiz"
        case "RedSaturation": return "Primária Vermelha · Saturação"
        case "GreenHue": return "Primária Verde · Matiz"
        case "GreenSaturation": return "Primária Verde · Saturação"
        case "BlueHue": return "Primária Azul · Matiz"
        case "BlueSaturation": return "Primária Azul · Saturação"
        default: return key
        }
    }

    /// Resumo de uma calibração numa linha.
    static func summary(_ v: CalibrationValues) -> String {
        var parts = [String]()
        if abs(v.temperatureScale - 1) >= 0.0005 { parts.append("Temperatura \(tempPercent(v.temperatureScale))") }
        if v.tintOffset != 0 { parts.append("Tint \(number(v.tintOffset, signed: true))") }
        for k in CalibrationValues.panelKeys where v.adjustment(k) != 0 {
            parts.append("\(panelShort(k)) \(number(v.adjustment(k), signed: true))")
        }
        return parts.isEmpty ? "Sem correção" : parts.joined(separator: " · ")
    }

    static func panelShort(_ key: String) -> String {
        switch key {
        case "ShadowTint": return "Sombras"
        case "RedHue": return "Vermelho matiz"
        case "RedSaturation": return "Vermelho sat."
        case "GreenHue": return "Verde matiz"
        case "GreenSaturation": return "Verde sat."
        case "BlueHue": return "Azul matiz"
        case "BlueSaturation": return "Azul sat."
        default: return key
        }
    }
}

// MARK: - Componentes

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08))
            )
    }
}

struct Pill: View {
    var text: String
    var color: Color
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.caption2.weight(.bold)) }
            Text(text).font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .foregroundStyle(color)
        .background(Capsule().fill(color.opacity(0.14)))
    }
}

struct SectionTitle: View {
    var title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            if let subtitle { Text(subtitle).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

struct EmptyStateView: View {
    var symbol: String
    var title: String
    var message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(Theme.accent.opacity(0.8))
            Text(title).font(.title3.weight(.semibold))
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Marca do app desenhada em SwiftUI (o mesmo desenho do ícone).
struct AppMark: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.96, green: 0.80, blue: 0.62), Color(red: 0.78, green: 0.40, blue: 0.27)],
                                     startPoint: .top, endPoint: .bottom))
            Circle()
                .fill(Theme.cream.opacity(0.95))
                .frame(width: size * 0.42, height: size * 0.42)
                .offset(y: size * 0.04)
            Rectangle()
                .fill(Color(red: 0.55, green: 0.25, blue: 0.18).opacity(0.85))
                .frame(width: size, height: size * 0.30)
                .offset(y: size * 0.35)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
    }
}

/// Linha com rótulo, explicação, controle deslizante e valor; mostra o padrão quando diferente.
struct ValueSlider: View {
    var title: String
    var help: String? = nil
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double = 1
    var defaultValue: Double? = nil
    var format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer()
                if let d = defaultValue, abs(d - value) > step / 2 {
                    Button {
                        value = d
                    } label: {
                        Text("padrão \(format(d))")
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help("Voltar ao valor padrão")
                }
                Text(format(value))
                    .font(.body.monospacedDigit())
                    .foregroundStyle(.primary)
                    .frame(minWidth: 70, alignment: .trailing)
            }
            HStack(spacing: 8) {
                Slider(value: $value, in: range, step: step)
                Stepper("", value: $value, in: range, step: step).labelsHidden()
            }
            if let help {
                Text(help).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }
}
