// Models.swift — core data model for the native Redact (隐码) port.
// Coordinates are pixels of the upright image, top-left origin (spec §2).
import Foundation
import SwiftUI
import UIKit
import Vision

struct PixelRect: Equatable, Codable {
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat
    var height: CGFloat

    var minX: CGFloat { x }
    var minY: CGFloat { y }
    var maxX: CGFloat { x + width }
    var maxY: CGFloat { y + height }
    var midX: CGFloat { x + width / 2 }
    var midY: CGFloat { y + height / 2 }
    var center: CGPoint { CGPoint(x: midX, y: midY) }

    func insetBy(dx: CGFloat, dy: CGFloat) -> PixelRect {
        PixelRect(x: x + dx, y: y + dy, width: width - dx * 2, height: height - dy * 2)
    }

    func clamped(to bounds: PixelRect) -> PixelRect {
        let nx = max(bounds.x, min(x, bounds.maxX - 1))
        let ny = max(bounds.y, min(y, bounds.maxY - 1))
        let nw = max(1, min(width, bounds.maxX - nx))
        let nh = max(1, min(height, bounds.maxY - ny))
        return PixelRect(x: nx, y: ny, width: nw, height: nh)
    }
}

struct TextLine {
    var text: String
    var rect: PixelRect
    var confidence: Float
    var observation: VNRecognizedTextObservation?
}

enum FindingKind: String, CaseIterable {
    case phone, idCard, bankCard, email, url, ip, code, plate, otp, secret
    case name, birthDate, address, face, barcode, ai, manual
}

enum FindingSource {
    case rule, ai, face, barcode, manual
}

struct RuleHit {
    var kind: FindingKind
    var label: String
    var start: Int // UTF-16 offsets into the raw line text
    var end: Int
    var text: String
    var priority: Int
}

struct Finding: Identifiable {
    var id: String
    var kind: FindingKind
    var label: String
    var text: String // matched value; never shown in full in UI (see maskSnippet)
    var rect: PixelRect
    var lineIndex: Int // OCR line index, or -1 for face/barcode/manual/ROI
    var enabled: Bool
    var source: FindingSource
    var isMediumAi: Bool = false
}

struct BarcodeObservation {
    var rect: PixelRect
    var payload: String?
    var symbology: String
}

enum MaskStyle: String, CaseIterable, Codable {
    case mosaic, solid, blur, rainbow
}

struct PreparedImage {
    var image: UIImage // upright, EXIF orientation baked in
    var width: Int
    var height: Int
    var scale: CGFloat // pixels per point

    var bounds: PixelRect { PixelRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)) }
}

struct SolidColor: Equatable {
    var r: Int
    var g: Int
    var b: Int

    var uiColor: UIColor { UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1) }
    var color: Color { Color(uiColor) }
}

// MARK: - Settings (UserDefaults key "redact.settings.v1", spec §11)

struct RedactSettings: Codable, Equatable {
    enum Language: String, Codable { case system, zh, en }
    enum AutoLoad: String, Codable { case none, latestScreenshot, clipboard }

    var language: Language = .system
    var autoLoad: AutoLoad = .none
    var lastStyle: MaskStyle = .mosaic
    var lastColorIndex: Int = 0 // 0-3 preset, -1 = custom
    var lastCustomColor: String = "#5856D6"
    var autoFace: Bool = true
    var autoName: Bool = true
    var autoBirthDate: Bool = true
    var autoAddress: Bool = true
    var autoEmail: Bool = true
    var autoPlate: Bool = true
    var autoCode: Bool = false
    var autoUrl: Bool = false
    var autoIp: Bool = false
    var autoAiMedium: Bool = false

    static let defaults = RedactSettings()
    private static let key = "redact.settings.v1"

    static func load() -> RedactSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let s = try? JSONDecoder().decode(RedactSettings.self, from: data) else {
            return .defaults
        }
        return s
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    func autoCover(for kind: FindingKind) -> Bool? {
        switch kind {
        case .face: return autoFace
        case .name: return autoName
        case .birthDate: return autoBirthDate
        case .address: return autoAddress
        case .email: return autoEmail
        case .plate: return autoPlate
        case .code: return autoCode
        case .url: return autoUrl
        case .ip: return autoIp
        default: return nil
        }
    }
}

func shouldAutoEnableKind(_ kind: FindingKind, settings: RedactSettings, isMediumAi: Bool = false) -> Bool {
    if isMediumAi && !settings.autoAiMedium { return false }
    if kind == .ai { return isMediumAi ? settings.autoAiMedium : true }
    if let v = settings.autoCover(for: kind) { return v }
    return true // phone, idCard, bankCard, otp, secret, manual: always covered
}

// MARK: - Solid presets (spec §11.1)

let solidPresets: [SolidColor] = [
    SolidColor(r: 0, g: 0, b: 0),       // black 曜石黑
    SolidColor(r: 255, g: 255, b: 255), // white 纯纸白
    SolidColor(r: 72, g: 72, b: 74),    // gray 深空灰
    SolidColor(r: 88, g: 86, b: 214),   // indigo 隐私靛
]

func parseColorToRgb(_ s: String) -> SolidColor {
    let t = s.trimmingCharacters(in: .whitespaces).lowercased()
    if t.hasPrefix("#") {
        let hex = String(t.dropFirst())
        if hex.count == 3, hex.allSatisfy({ $0.isHexDigit }) {
            let chars = Array(hex)
            let r = Int(String(repeating: chars[0], count: 2), radix: 16) ?? 0
            let g = Int(String(repeating: chars[1], count: 2), radix: 16) ?? 0
            let b = Int(String(repeating: chars[2], count: 2), radix: 16) ?? 0
            return SolidColor(r: r, g: g, b: b)
        }
        if hex.count == 6, hex.allSatisfy({ $0.isHexDigit }) {
            let r = Int(hex.prefix(2), radix: 16) ?? 0
            let g = Int(hex.dropFirst(2).prefix(2), radix: 16) ?? 0
            let b = Int(hex.dropFirst(4).prefix(2), radix: 16) ?? 0
            return SolidColor(r: r, g: g, b: b)
        }
    }
    if t.hasPrefix("rgb") {
        let nums = t.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        if nums.count >= 3 { return SolidColor(r: nums[0], g: nums[1], b: nums[2]) }
    }
    return SolidColor(r: 0, g: 0, b: 0)
}

func maskSnippet(for finding: Finding) -> String {
    switch finding.kind {
    case .face, .barcode, .manual:
        return finding.text
    default:
        let t = finding.text
        if t.count <= 4 {
            guard let first = t.first else { return t }
            return "\(first)••"
        }
        let head = String(t.prefix(3))
        let tail = String(t.suffix(4))
        return "\(head) •••• \(tail)"
    }
}

let maxFindings = 180
