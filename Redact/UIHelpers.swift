// UIHelpers.swift — shared UI helpers for the native Redact (隐码) port.
// Toast display lives in ContentView (via onToast closures); haptics, color
// helpers, kind tints, the ambient dock gradient, and the share-sheet wrapper
// live here so ContentView and Sheets.swift can share them.
import SwiftUI
import UIKit

/// Light/medium haptic feedback.
func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}

/// HSL (h in degrees 0..<360, s/l in 0...1) -> SwiftUI Color.
func hslColor(h: CGFloat, s: CGFloat, l: CGFloat, alpha: CGFloat = 1) -> Color {
    let hh = ((h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)) / 60
    let c = (1 - abs(2 * l - 1)) * s
    let x = c * (1 - abs(hh.truncatingRemainder(dividingBy: 2) - 1))
    let m = l - c / 2
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
    if hh < 1 { r = c; g = x }
    else if hh < 2 { r = x; g = c }
    else if hh < 3 { g = c; b = x }
    else if hh < 4 { g = x; b = c }
    else if hh < 5 { r = x; b = c }
    else { r = c; b = x }
    return Color(red: r + m, green: g + m, blue: b + m, opacity: alpha)
}

/// SwiftUI Color -> "#RRGGBB" (for persisting the custom solid color).
func colorToHex(_ color: Color) -> String {
    let ui = UIColor(color)
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    ui.getRed(&r, green: &g, blue: &b, alpha: &a)
    return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
}

func hexToColor(_ hex: String) -> Color {
    parseColorToRgb(hex).color
}

/// Localized mask-style label ("style_mosaic" etc.).
func styleLabel(_ style: MaskStyle, _ lang: I18n.Lang) -> String {
    I18n.t("style_" + style.rawValue, lang)
}

/// Tinted icon color per finding kind (spec §13.8 KIND_META).
func kindTint(_ kind: FindingKind) -> Color {
    switch kind {
    case .face: return .pink
    case .barcode: return .gray
    case .phone: return .blue
    case .idCard: return .indigo
    case .bankCard: return .teal
    case .email: return .cyan
    case .url: return .blue
    case .ip: return .mint
    case .code: return .gray
    case .plate: return .green
    case .otp: return .orange
    case .secret: return .red
    case .name: return .indigo
    case .birthDate: return .orange
    case .address: return .green
    case .ai: return .purple
    case .manual: return .teal
    }
}

/// Dock ambient gradient (spec §15). Extraction is deferred (v1.1); always uses
/// DEFAULT_AMBIENT hues (242, 208), sat 0.58.
func ambientGradient(scheme: ColorScheme) -> LinearGradient {
    if scheme == .dark {
        return LinearGradient(
            gradient: Gradient(stops: [
                .init(color: hslColor(h: 242, s: 0.58, l: 0.48, alpha: 0.34), location: 0),
                .init(color: hslColor(h: 208, s: 0.522, l: 0.42, alpha: 0.20), location: 0.55),
                .init(color: Color(red: 24 / 255, green: 24 / 255, blue: 30 / 255, opacity: 0.62), location: 1),
            ]),
            startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    return LinearGradient(
        gradient: Gradient(stops: [
            .init(color: hslColor(h: 242, s: 0.58, l: 0.56, alpha: 0.24), location: 0),
            .init(color: hslColor(h: 208, s: 0.522, l: 0.52, alpha: 0.14), location: 0.55),
            .init(color: Color.white.opacity(0.55), location: 1),
        ]),
        startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Dock hairline border tint (spec §15).
func ambientBorderTint(scheme: ColorScheme) -> Color {
    hslColor(h: 242, s: 0.58, l: 0.56, alpha: scheme == .dark ? 0.42 : 0.30)
}

/// UIActivityViewController wrapper for the share sheet.
struct ActivityView: UIViewControllerRepresentable {
    var activityItems: [Any]
    var onComplete: ((Bool) -> Void)?

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        vc.completionWithItemsHandler = { _, completed, _, _ in
            onComplete?(completed)
        }
        return vc
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
