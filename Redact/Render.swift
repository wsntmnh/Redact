// Render.swift — pixel baking: mosaic / solid / blur / rainbow (spec §9).
// Export is always a fresh PNG re-encoded from pixels (no EXIF/GPS).
import Foundation
import UIKit
import CoreImage

enum Render {
    static let rainbowStops: [(t: CGFloat, r: Int, g: Int, b: Int)] = [
        (0.00, 255, 59, 48),
        (0.17, 255, 149, 0),
        (0.34, 255, 204, 0),
        (0.52, 52, 199, 89),
        (0.70, 0, 148, 255),
        (0.86, 88, 86, 214),
        (1.00, 175, 82, 222),
    ]

    /// Bakes every enabled finding into a new UIImage. Returns the original image
    /// unchanged when no finding is enabled.
    static func renderMasked(prep: PreparedImage, findings: [Finding], style: MaskStyle, solidColor: SolidColor) -> UIImage {
        let enabled = findings.filter { $0.enabled }
        guard !enabled.isEmpty else { return prep.image }
        let W = prep.width
        let H = prep.height
        guard let cg = prep.image.cgImage else { return prep.image }
        // median text height over enabled findings excluding face/manual/barcode
        let textHeights = enabled.filter { $0.kind != .face && $0.kind != .manual && $0.kind != .barcode }.map { $0.rect.height }
        let heights = textHeights.isEmpty ? enabled.map { $0.rect.height } : textHeights
        let sorted = heights.sorted()
        let median = sorted[sorted.count / 2]
        let baseCell = max(6, min(48, round(median * 0.55)))
        let baseRadius = max(6, round(median * 0.9))

        // bitmap context (RGBA8 sRGB)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                                  space: colorSpace,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let data = ctx.data else { return prep.image }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
        let pixels = data.bindMemory(to: UInt8.self, capacity: W * H * 4)
        let bytesPerRow = W * 4

        func clampRect(_ r: PixelRect) -> PixelRect {
            let x0 = max(0, Int(r.x.rounded()))
            let y0 = max(0, Int(r.y.rounded()))
            let x1 = min(W, Int((r.x + r.width).rounded()))
            let y1 = min(H, Int((r.y + r.height).rounded()))
            guard x1 > x0, y1 > y0 else { return PixelRect(x: 0, y: 0, width: 0, height: 0) }
            return PixelRect(x: CGFloat(x0), y: CGFloat(y0), width: CGFloat(x1 - x0), height: CGFloat(y1 - y0))
        }

        func fillRect(_ r: PixelRect, r: Int, g: Int, b: Int) {
            let cr = clampRect(r)
            guard cr.width > 0, cr.height > 0 else { return }
            let x0 = Int(cr.x), y0 = Int(cr.y), x1 = Int(cr.x + cr.width), y1 = Int(cr.y + cr.height)
            for y in y0..<y1 {
                var p = y * bytesPerRow + x0 * 4
                for _ in x0..<x1 {
                    pixels[p] = UInt8(r); pixels[p + 1] = UInt8(g); pixels[p + 2] = UInt8(b); pixels[p + 3] = 255
                    p += 4
                }
            }
        }

        func mosaicRect(_ r: PixelRect, cell: CGFloat) {
            let cr = clampRect(r)
            guard cr.width > 0, cr.height > 0 else { return }
            let c = max(1, Int(cell.rounded()))
            var cy = Int(cr.y)
            while cy < Int(cr.y + cr.height) {
                var cx = Int(cr.x)
                while cx < Int(cr.x + cr.width) {
                    let ex = min(cx + c, Int(cr.x + cr.width))
                    let ey = min(cy + c, Int(cr.y + cr.height))
                    var sr = 0, sg = 0, sb = 0, n = 0
                    for y in cy..<ey {
                        var p = y * bytesPerRow + cx * 4
                        for _ in cx..<ex {
                            sr += Int(pixels[p]); sg += Int(pixels[p + 1]); sb += Int(pixels[p + 2]); n += 1
                            p += 4
                        }
                    }
                    guard n > 0 else { cx = ex; continue }
                    let mr = sr / n, mg = sg / n, mb = sb / n
                    for y in cy..<ey {
                        var p = y * bytesPerRow + cx * 4
                        for _ in cx..<ex {
                            pixels[p] = UInt8(mr); pixels[p + 1] = UInt8(mg); pixels[p + 2] = UInt8(mb); pixels[p + 3] = 255
                            p += 4
                        }
                    }
                    cx = ex
                }
                cy += c
            }
        }

        func rainbowColor(at t: CGFloat) -> (Int, Int, Int) {
            let tt = max(0, min(1, t))
            for i in 0..<(rainbowStops.count - 1) {
                let a = rainbowStops[i], b = rainbowStops[i + 1]
                if tt >= a.t && tt <= b.t {
                    let f = b.t > a.t ? (tt - a.t) / (b.t - a.t) : 0
                    let r = Int(CGFloat(a.r) + (CGFloat(b.r) - CGFloat(a.r)) * f)
                    let g = Int(CGFloat(a.g) + (CGFloat(b.g) - CGFloat(a.g)) * f)
                    let b2 = Int(CGFloat(a.b) + (CGFloat(b.b) - CGFloat(a.b)) * f)
                    return (r, g, b2)
                }
            }
            let last = rainbowStops.last!
            return (last.r, last.g, last.b)
        }

        // blur via Core Image on the cropped region (fallback to mosaic on failure)
        let ciContext = CIContext(options: [.workingColorSpace: NSNull()])
        func blurRect(_ r: PixelRect, radius: CGFloat) -> Bool {
            let cr = clampRect(r)
            guard cr.width > 0, cr.height > 0 else { return false }
            guard let full = CIImage(cgImage: cg) else { return false }
            let cropRect = CGRect(x: cr.x, y: CGFloat(H) - cr.y - cr.height, width: cr.width, height: cr.height)
            let cropped = full.cropped(to: cropRect)
            guard let filter = CIFilter(name: "CIGaussianBlur") else { return false }
            filter.setValue(cropped, forKey: kCIInputImageKey)
            filter.setValue(max(2, radius), forKey: kCIInputRadiusKey)
            guard let blurred = filter.outputImage else { return false }
            let clamped = blurred.clampedToExtent().cropped(to: cropRect)
            guard let outCG = ciContext.createCGImage(clamped, from: cropRect) else { return false }
            // draw blurred pixels back into the bitmap (flip Y)
            guard let bctx = CGContext(data: nil, width: Int(cr.width), height: Int(cr.height), bitsPerComponent: 8,
                                       bytesPerRow: Int(cr.width) * 4, space: colorSpace,
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
                  let bdata = bctx.data else { return false }
            bctx.draw(outCG, in: CGRect(x: 0, y: 0, width: cr.width, height: cr.height))
            let bp = bdata.bindMemory(to: UInt8.self, capacity: Int(cr.width) * Int(cr.height) * 4)
            let x0 = Int(cr.x), y0 = Int(cr.y)
            for y in 0..<Int(cr.height) {
                let dstY = y0 + y
                var sp = y * Int(cr.width) * 4
                var dp = dstY * bytesPerRow + x0 * 4
                for _ in 0..<Int(cr.width) {
                    pixels[dp] = bp[sp]; pixels[dp + 1] = bp[sp + 1]; pixels[dp + 2] = bp[sp + 2]; pixels[dp + 3] = 255
                    sp += 4; dp += 4
                }
            }
            return true
        }

        for f in enabled {
            let isArea = f.kind == .face || f.kind == .manual
            let shortSide = min(f.rect.width, f.rect.height)
            let cell = isArea ? max(baseCell, min(64, round(shortSide * 0.16))) : baseCell
            let radius = isArea ? max(baseRadius, min(72, round(shortSide * 0.24))) : baseRadius
            switch style {
            case .mosaic:
                mosaicRect(f.rect, cell: cell)
            case .solid:
                fillRect(f.rect, r: solidColor.r, g: solidColor.g, b: solidColor.b)
            case .blur:
                if !blurRect(f.rect, radius: radius) {
                    mosaicRect(f.rect, cell: cell)
                }
            case .rainbow:
                let cr = clampRect(f.rect)
                guard cr.width > 0, cr.height > 0 else { continue }
                let x0 = Int(cr.x), y0 = Int(cr.y), x1 = Int(cr.x + cr.width), y1 = Int(cr.y + cr.height)
                for x in x0..<x1 {
                    let t = cr.width > 1 ? CGFloat(x - x0) / CGFloat(cr.width - 1) : 0
                    let (r, g, b) = rainbowColor(at: t)
                    for y in y0..<y1 {
                        let p = y * bytesPerRow + x * 4
                        pixels[p] = UInt8(r); pixels[p + 1] = UInt8(g); pixels[p + 2] = UInt8(b); pixels[p + 3] = 255
                    }
                }
            }
        }
        guard let outCG = ctx.makeImage() else { return prep.image }
        return UIImage(cgImage: outCG, scale: 1, orientation: .up)
    }

    /// PNG re-encoded from pixels — strips GPS/EXIF.
    static func pngData(of image: UIImage) -> Data? {
        image.pngData()
    }
}
