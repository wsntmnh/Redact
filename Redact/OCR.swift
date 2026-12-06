// OCR.swift — Vision OCR, face/barcode detection, substring→rect (spec §4).
import Foundation
import UIKit
import Vision
import ImageIO

enum OCR {
    static let languages = ["zh-Hans", "zh-Hant", "en-US"]
    static let maxLongSidePx: CGFloat = 4096
    static let maxPixels: CGFloat = 15_500_000
    static let visionLongSide: CGFloat = 3000

    // MARK: - prepare: EXIF bake-in + downsample, one pixel coordinate space

    static func prepare(_ image: UIImage) -> PreparedImage {
        guard let cg = image.cgImage else {
            return PreparedImage(image: image, width: Int(image.size.width), height: Int(image.size.height), scale: image.scale)
        }
        let rawW = CGFloat(cg.width)
        let rawH = CGFloat(cg.height)
        // orientation swap: .left/.right swap width/height in the upright frame
        let sideways = image.imageOrientation == .left || image.imageOrientation == .leftMirrored
            || image.imageOrientation == .right || image.imageOrientation == .rightMirrored
        let upW = sideways ? rawH : rawW
        let upH = sideways ? rawW : rawH
        let longPx = max(upW, upH)
        let rawPixels = upW * upH
        var ratio = min(1, maxLongSidePx / longPx)
        ratio = min(ratio, sqrt(maxPixels / rawPixels))
        let targetW = max(1, Int((upW * ratio).rounded()))
        let targetH = max(1, Int((upH * ratio).rounded()))
        // fast path: already upright and within limits
        if ratio >= 0.999 && image.imageOrientation == .up {
            return PreparedImage(image: image, width: Int(upW), height: Int(upH), scale: image.scale)
        }
        // draw upright into an RGBA8 sRGB bitmap (bakes EXIF orientation)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: targetW, height: targetH,
                                  bitsPerComponent: 8, bytesPerRow: targetW * 4,
                                  space: colorSpace,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let out = ctx.makeImage() else {
            return PreparedImage(image: image, width: Int(upW), height: Int(upH), scale: image.scale)
        }
        // draw the UIImage (orientation-aware) into the context
        UIGraphicsPushContext(ctx)
        image.draw(in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        UIGraphicsPopContext()
        guard let final = ctx.makeImage() else {
            return PreparedImage(image: image, width: Int(upW), height: Int(upH), scale: image.scale)
        }
        _ = out
        let ui = UIImage(cgImage: final, scale: 1, orientation: .up)
        return PreparedImage(image: ui, width: targetW, height: targetH, scale: 1)
    }

    // MARK: - rotate90Clockwise: editor rotate button (90° clockwise)

    /// Rotate an image 90° clockwise. Works in pixels (scale 1, orientation .up)
    /// so the result feeds cleanly back into `prepare`.
    static func rotate90Clockwise(_ image: UIImage) -> UIImage {
        guard let cg = image.cgImage else { return image }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        let newSize = CGSize(width: h, height: w)
        UIGraphicsBeginImageContextWithOptions(newSize, false, 1)
        guard let ctx = UIGraphicsGetCurrentContext() else { return image }
        ctx.translateBy(x: h / 2, y: w / 2)
        ctx.rotate(by: .pi / 2)
        ctx.draw(cg, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        let out = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return out ?? image
    }

    // MARK: - readLines: Vision OCR

    static func readLines(_ prep: PreparedImage) -> [TextLine] {
        guard let cg = prep.image.cgImage else { return [] }
        // downscale for Vision only (long side 3000)
        let visionImage: CGImage
        let longSide = max(prep.width, prep.height)
        if CGFloat(longSide) > visionLongSide {
            let ratio = visionLongSide / CGFloat(longSide)
            let tw = max(1, Int(CGFloat(prep.width) * ratio))
            let th = max(1, Int(CGFloat(prep.height) * ratio))
            guard let ctx = CGContext(data: nil, width: tw, height: th, bitsPerComponent: 8,
                                      bytesPerRow: tw * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
                  let thumb = ctx.makeImage() else { return [] }
            UIGraphicsPushContext(ctx)
            prep.image.draw(in: CGRect(x: 0, y: 0, width: tw, height: th))
            UIGraphicsPopContext()
            guard let v = ctx.makeImage() else { return [] }
            _ = thumb
            visionImage = v
        } else {
            visionImage = cg
        }
        let W = CGFloat(prep.width)
        let H = CGFloat(prep.height)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.01
        let handler = VNImageRequestHandler(cgImage: visionImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        var lines: [TextLine] = []
        for obs in (request.results as? [VNRecognizedTextObservation]) ?? [] {
            guard let cand = obs.topCandidates(1).first else { continue }
            let box = obs.boundingBox
            // normalized bottom-left -> top-left pixels
            let x = box.origin.x * W
            let y = (1 - box.origin.y - box.size.height) * H
            let w = box.size.width * W
            let h = box.size.height * H
            guard w >= 2, h >= 2 else { continue }
            lines.append(TextLine(text: cand.string, rect: PixelRect(x: x, y: y, width: w, height: h), confidence: cand.confidence, observation: obs))
        }
        return lines
    }

    // MARK: - Face / barcode detection

    static func detectFaceRects(_ prep: PreparedImage) -> [PixelRect] {
        guard let cg = prep.image.cgImage else { return [] }
        let W = CGFloat(prep.width)
        let H = CGFloat(prep.height)
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do { try handler.perform([request]) } catch { return [] }
        var out: [PixelRect] = []
        for obs in (request.results as? [VNFaceObservation]) ?? [] {
            guard obs.confidence >= 0.3 else { continue }
            let box = obs.boundingBox
            var x = box.origin.x * W
            var y = (1 - box.origin.y - box.size.height) * H
            var w = box.size.width * W
            var h = box.size.height * H
            guard w >= 12, h >= 12 else { continue }
            // pad 8% horizontal, 10% vertical
            let padX = w * 0.08
            let padY = h * 0.10
            x = max(0, x - padX); y = max(0, y - padY)
            w = min(W - x, w + padX * 2); h = min(H - y, h + padY * 2)
            out.append(PixelRect(x: x, y: y, width: w, height: h))
        }
        return out
    }

    static func detectBarcodeRects(_ prep: PreparedImage) -> [BarcodeObservation] {
        guard let cg = prep.image.cgImage else { return [] }
        let W = CGFloat(prep.width)
        let H = CGFloat(prep.height)
        let request = VNDetectBarcodesRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do { try handler.perform([request]) } catch { return [] }
        var out: [BarcodeObservation] = []
        for obs in (request.results as? [VNBarcodeObservation]) ?? [] {
            let box = obs.boundingBox
            var x = box.origin.x * W
            var y = (1 - box.origin.y - box.size.height) * H
            var w = box.size.width * W
            var h = box.size.height * H
            guard w >= 8, h >= 8 else { continue }
            let padX = min(6, w * 0.06)
            let padY = min(6, h * 0.06)
            x = max(0, x - padX); y = max(0, y - padY)
            w = min(W - x, w + padX * 2); h = min(H - y, h + padY * 2)
            out.append(BarcodeObservation(rect: PixelRect(x: x, y: y, width: w, height: h), payload: obs.payloadStringValue, symbology: obs.symbology.rawValue))
        }
        return out
    }

    // MARK: - Substring -> rect (spec §4.6)

    static func estimateRect(line: TextLine, start: Int, end: Int, prep: PreparedImage) -> PixelRect? {
        let text = line.text
        let ns = text as NSString
        let textLen = ns.length
        let s = max(0, min(start, textLen))
        let e = max(0, min(end, textLen))
        guard e > s else { return nil }
        // primary: Vision boundingBox(for:) lives on the top candidate (VNRecognizedText)
        if let obs = line.observation, let candidate = obs.topCandidates(1).first {
            let startIdx = String.Index(utf16Offset: s, in: text)
            let endIdx = String.Index(utf16Offset: e, in: text)
            if let quad = try? candidate.boundingBox(for: startIdx..<endIdx) {
                let W = CGFloat(prep.width)
                let H = CGFloat(prep.height)
                // quad is normalized bottom-left; use its bounding box
                let xs = [quad.topLeft.x, quad.topRight.x, quad.bottomLeft.x, quad.bottomRight.x]
                let ys = [quad.topLeft.y, quad.topRight.y, quad.bottomLeft.y, quad.bottomRight.y]
                let minX = xs.min() ?? 0, maxX = xs.max() ?? 0
                let minY = ys.min() ?? 0, maxY = ys.max() ?? 0
                var rx = minX * W
                var ry = (1 - maxY) * H
                var rw = (maxX - minX) * W
                var rh = (maxY - minY) * H
                guard rw >= 3 else { return charWidthRect(line: line, start: s, end: e) }
                guard rx >= line.rect.x - line.rect.height, rx + rw <= line.rect.x + line.rect.width + line.rect.height else {
                    return charWidthRect(line: line, start: s, end: e)
                }
                let padX = min(3, rw * 0.05)
                let padY = max(1, rh * 0.1)
                rx = max(0, rx - padX)
                ry = max(0, ry - padY * 0.5)
                rw = min(CGFloat(prep.width) - rx, rw + padX * 2)
                rh = min(CGFloat(prep.height) - ry, rh + padY)
                guard rw >= 2, rh >= 2 else { return nil }
                return PixelRect(x: rx, y: ry, width: rw, height: rh)
            }
        }
        return charWidthRect(line: line, start: s, end: e)
    }

    private static func charWidth(of ch: Character) -> CGFloat {
        guard let scalar = ch.unicodeScalars.first else { return 0.6 }
        let v = scalar.value
        if (0x2E80...0xFFEF).contains(v) { return 1.0 }
        if v == 0x3000 { return 1.0 }
        if ch == " " { return 0.3 }
        if "iIjl.,:;!|'`()[]".contains(ch) { return 0.3 }
        if ch.isNumber { return 0.6 }
        if ch.isUppercase { return 0.68 }
        if ch.isLowercase { return 0.55 }
        return 0.6
    }

    private static func charWidthRect(line: TextLine, start: Int, end: Int) -> PixelRect? {
        let text = line.text
        let ns = text as NSString
        let textLen = ns.length
        let s = max(0, min(start, textLen))
        let e = max(0, min(end, textLen))
        guard e > s else { return nil }
        // whole-line match: use the Vision line box directly
        if s == 0 && e >= textLen {
            let padY = max(1, line.rect.height * 0.12)
            let y = max(0, line.rect.y - padY * 0.5)
            let h = line.rect.height + padY
            return PixelRect(x: line.rect.x, y: y, width: line.rect.width, height: h)
        }
        // proportional widths over UTF-16 offsets
        func widthUpTo(_ idx: Int) -> CGFloat {
            var w: CGFloat = 0
            let sub = ns.substring(to: min(idx, textLen))
            for ch in sub { w += charWidth(of: ch) }
            return w
        }
        let total = widthUpTo(textLen)
        guard total > 0 else { return nil }
        let before = widthUpTo(s)
        let span = widthUpTo(e) - before
        var x = line.rect.x + (before / total) * line.rect.width
        var w = max(3, (span / total) * line.rect.width)
        let pad = min(2, w * 0.06)
        x = max(line.rect.x, x - pad)
        w = min(line.rect.x + line.rect.width - x, w + pad * 2)
        let padY = max(1, line.rect.height * 0.12)
        let y = max(0, line.rect.y - padY * 0.5)
        let h = line.rect.height + padY
        guard w >= 2, h >= 2 else { return nil }
        return PixelRect(x: x, y: y, width: w, height: h)
    }
}
