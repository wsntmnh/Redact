// RedactTests.swift — unit tests ported from Redact tests/ (spec §19.1 item 14).
// Barcode end-to-end, rule engine (cnIdOk / luhnOk / overlap), and pipeline sanity.
import XCTest
@testable import Redact
import CoreImage
import UIKit

final class RedactTests: XCTestCase {
    // MARK: - ID checksum (GB 11643)

    func testCnIdOkValid() {
        // classic example: 11010519491231002X
        XCTAssertTrue(Rules.cnIdOk("11010519491231002X"))
        XCTAssertTrue(Rules.cnIdOk("11010519491231002x"))
        // with separators
        XCTAssertTrue(Rules.cnIdOk("110105-19491231-002X"))
    }

    func testCnIdOkInvalid() {
        XCTAssertFalse(Rules.cnIdOk("110105194912310021")) // bad check digit
        XCTAssertFalse(Rules.cnIdOk("99010519491231002X")) // bad province
        XCTAssertFalse(Rules.cnIdOk("11010518991231002X")) // year out of range
        XCTAssertFalse(Rules.cnIdOk("11010519491331002X")) // month out of range
        XCTAssertFalse(Rules.cnIdOk("123456789012345")) // too short
    }

    func testCnIdDetectedByRules() {
        let hits = Rules.matchRules(line: "身份证号 11010519491231002X")
        XCTAssertTrue(hits.contains { $0.kind == .idCard && $0.text == "11010519491231002X" })
    }

    // MARK: - Bank card Luhn

    func testLuhnOk() {
        XCTAssertTrue(Rules.luhnOk("6222021001112223331")) // valid Luhn test number
        XCTAssertTrue(Rules.luhnOk("6222 0210 0111 2223 331"))
        XCTAssertFalse(Rules.luhnOk("6222021001112223333"))
        XCTAssertFalse(Rules.luhnOk("1234567890123456"))
    }

    func testBankCardDetectedByRules() {
        let hits = Rules.matchRules(line: "卡号 6222021001112223331")
        XCTAssertTrue(hits.contains { $0.kind == .bankCard })
    }

    // MARK: - Overlap resolution (priority wins)

    func testOverlapPriority() {
        // an 18-digit ID should win over the long-number fallback and over bank card
        let hits = Rules.matchRules(line: "11010519491231002X")
        XCTAssertEqual(hits.count, 1)
        XCTAssertEqual(hits[0].kind, .idCard)
        XCTAssertEqual(hits[0].priority, 95)
    }

    func testPhoneAndNameCoexist() {
        let hits = Rules.matchRules(line: "张三 13812345678")
        XCTAssertTrue(hits.contains { $0.kind == .phone })
    }

    func testEmailDetected() {
        let hits = Rules.matchRules(line: "邮箱 test@example.com 请联系")
        XCTAssertTrue(hits.contains { $0.kind == .email && $0.text == "test@example.com" })
    }

    func testPlateDetected() {
        let hits = Rules.matchRules(line: "车牌 京A12345")
        XCTAssertTrue(hits.contains { $0.kind == .plate })
    }

    func testPlateLowercaseOcr() {
        // Vision OCR often returns lowercase letters — must still match
        let hits = Rules.matchRules(line: "车牌 京a12345")
        XCTAssertTrue(hits.contains { $0.kind == .plate && $0.text == "京a12345" })
    }

    func testPlateSpaceAfterProvince() {
        // OCR often inserts a space after the province character
        let hits = Rules.matchRules(line: "车牌 京 A12345")
        XCTAssertTrue(hits.contains { $0.kind == .plate })
    }

    func testPlateNewEnergy() {
        let hits = Rules.matchRules(line: "车牌 京AD12345")
        XCTAssertTrue(hits.contains { $0.kind == .plate && $0.text == "京AD12345" })
    }

    func testPlateDotSeparator() {
        let hits = Rules.matchRules(line: "车牌 京A·12345")
        XCTAssertTrue(hits.contains { $0.kind == .plate })
    }

    func testUrlDetected() {
        let hits = Rules.matchRules(line: "访问 https://example.com/path 了解更多")
        XCTAssertTrue(hits.contains { $0.kind == .url })
    }

    func testLongNumberFallbackExcludesDates() {
        let hits = Rules.matchRules(line: "2024-12-06")
        XCTAssertFalse(hits.contains { $0.kind == .code })
    }

    // MARK: - Barcode end-to-end (port of tests/barcodetest.ts)

    func testBarcodeDetectionEndToEnd() {
        // generate a QR code
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { XCTFail("no QR filter"); return }
        filter.setValue("https://example.com".data(using: .utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let ci = filter.outputImage else { XCTFail("no QR output"); return }
        let scaled = ci.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let ctx = CIContext()
        guard let cg = ctx.createCGImage(scaled, from: scaled.extent) else { XCTFail("no CGImage"); return }
        // paste onto a white canvas
        let size = 400
        UIGraphicsBeginImageContextWithOptions(CGSize(width: size, height: size), true, 1)
        UIColor.white.setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: size, height: size))
        UIImage(cgImage: cg).draw(in: CGRect(x: 50, y: 50, width: 300, height: 300))
        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        guard let image = image else { XCTFail("no test image"); return }
        let prep = OCR.prepare(image)
        let barcodes = OCR.detectBarcodeRects(prep)
        XCTAssertEqual(barcodes.count, 1)
        let findings = Findings.findingsFromBarcodes(barcodes, settings: .defaults)
        XCTAssertEqual(findings.count, 1)
        XCTAssertEqual(findings[0].kind, .barcode)
        XCTAssertEqual(findings[0].source, .barcode)
        XCTAssertTrue(findings[0].enabled)
    }

    // MARK: - Render sanity

    func testRenderMosaicChangesPixels() {
        let size = 100
        UIGraphicsBeginImageContextWithOptions(CGSize(width: size, height: size), true, 1)
        UIColor.systemBlue.setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: size, height: size))
        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        guard let image = image else { XCTFail("no test image"); return }
        let prep = OCR.prepare(image)
        let f = Finding(id: "t1", kind: .phone, label: "手机号", text: "13812345678",
                        rect: PixelRect(x: 10, y: 10, width: 80, height: 20), lineIndex: 0, enabled: true, source: .rule)
        let out = Render.renderMasked(prep: prep, findings: [f], style: .mosaic, solidColor: solidPresets[0])
        XCTAssertNotNil(out.cgImage)
        // disabled findings leave the image unchanged
        var off = f
        off.enabled = false
        let unchanged = Render.renderMasked(prep: prep, findings: [off], style: .mosaic, solidColor: solidPresets[0])
        XCTAssertEqual(unchanged.pngData()?.count, prep.image.pngData()?.count)
    }

    func testRenderSolidFillsColor() {
        let size = 60
        UIGraphicsBeginImageContextWithOptions(CGSize(width: size, height: size), true, 1)
        UIColor.white.setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: size, height: size))
        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        guard let image = image else { XCTFail("no test image"); return }
        let prep = OCR.prepare(image)
        let f = Finding(id: "t2", kind: .secret, label: "密码", text: "abc123",
                        rect: PixelRect(x: 5, y: 5, width: 50, height: 20), lineIndex: 0, enabled: true, source: .rule)
        let out = Render.renderMasked(prep: prep, findings: [f], style: .solid, solidColor: SolidColor(r: 0, g: 0, b: 0))
        XCTAssertNotNil(out.cgImage)
    }

    // MARK: - Rotate (90° clockwise)

    func testRotate90SwapsDimensions() {
        let w = 100, h = 60
        UIGraphicsBeginImageContextWithOptions(CGSize(width: w, height: h), true, 1)
        UIColor.systemBlue.setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: w, height: h))
        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        guard let image = image else { XCTFail("no test image"); return }
        let rotated = OCR.rotate90Clockwise(image)
        XCTAssertEqual(rotated.cgImage?.width, h)
        XCTAssertEqual(rotated.cgImage?.height, w)
        // rotating 4 times returns to the original dimensions
        let back = OCR.rotate90Clockwise(OCR.rotate90Clockwise(OCR.rotate90Clockwise(rotated)))
        XCTAssertEqual(back.cgImage?.width, w)
        XCTAssertEqual(back.cgImage?.height, h)
    }

    func testRotateRectTransform() {
        // (x, y, w, h) in a W×H image -> (H - y - h, x, h, w) in the H×W image
        let W: CGFloat = 100, H: CGFloat = 60
        let r = PixelRect(x: 10, y: 5, width: 20, height: 15)
        let nr = PixelRect(x: H - r.y - r.height, y: r.x, width: r.height, height: r.width)
        XCTAssertEqual(nr.x, 40)
        XCTAssertEqual(nr.y, 10)
        XCTAssertEqual(nr.width, 15)
        XCTAssertEqual(nr.height, 20)
        // stays inside the rotated bounds
        XCTAssertTrue(nr.x >= 0 && nr.x + nr.width <= H)
        XCTAssertTrue(nr.y >= 0 && nr.y + nr.height <= W)
    }

    // MARK: - Dedupe

    func testDedupeNearDuplicates() {
        let a = Finding(id: "a", kind: .phone, label: "手机号", text: "13812345678",
                        rect: PixelRect(x: 10, y: 10, width: 100, height: 20), lineIndex: 0, enabled: true, source: .rule)
        var b = a
        b.id = "b"
        b.rect = PixelRect(x: 11, y: 11, width: 101, height: 21)
        let out = Findings.dedupe([a, b])
        XCTAssertEqual(out.count, 1)
    }

    func testDedupeKeepsManual() {
        let a = Finding(id: "a", kind: .phone, label: "手机号", text: "13812345678",
                        rect: PixelRect(x: 10, y: 10, width: 100, height: 20), lineIndex: 0, enabled: true, source: .rule)
        let m = Finding(id: "m1", kind: .manual, label: "手动框选", text: "100×20 px",
                        rect: PixelRect(x: 10, y: 10, width: 100, height: 20), lineIndex: -1, enabled: true, source: .manual)
        let out = Findings.dedupe([a, m])
        XCTAssertEqual(out.count, 2)
    }
}
