// Findings.swift — findings assembly pipeline (spec §5–7).
import Foundation
import NaturalLanguage
import UIKit

enum Findings {
    // MARK: - Entry point

    static func findingsFromLines(_ lines: [TextLine], settings: RedactSettings) -> [Finding] {
        var out: [Finding] = []
        // 1. single-line rules
        for (i, line) in lines.enumerated() {
            let hits = Rules.matchRules(line: line.text)
            for (j, hit) in hits.enumerated() {
                guard let rect = OCR.estimateRect(line: line, start: hit.start, end: hit.end, prep: currentPrep) else { continue }
                out.append(Finding(id: "r\(i)-\(j)", kind: hit.kind, label: hit.label, text: hit.text, rect: rect, lineIndex: i, enabled: shouldAutoEnableKind(hit.kind, settings: settings), source: .rule))
            }
        }
        // 2. stitched horizontal rows
        out += collectStitchedRowHits(lines: lines, settings: settings)
        // 3. cross-box label-value pairing
        out += collectCrossBoxHits(lines: lines, settings: settings)
        // 4. ID-card spatial layout
        if let layout = analyzeIdCardStructure(lines: lines) {
            out += collectIdCardLayoutHits(lines: lines, layout: layout, settings: settings)
        }
        // 5. system NLP
        out += scanWithSystemNlp(lines: lines, settings: settings)
        // 6. multiline address continuations
        out += collectMultilineAddressContinuations(lines: lines, findings: out, settings: settings)
        return dedupe(out)
    }

    // The prepared image for estimateRect (set by the caller before running the pipeline).
    static var currentPrep: PreparedImage = PreparedImage(image: UIImage(), width: 1, height: 1, scale: 1)

    static func findingsFromFaces(_ rects: [PixelRect], settings: RedactSettings, labelPrefix: String = "Face") -> [Finding] {
        rects.enumerated().map { i, r in
            Finding(id: "face-\(i)", kind: .face, label: labelPrefix, text: "Face #\(i + 1)", rect: r, lineIndex: -1, enabled: shouldAutoEnableKind(.face, settings: settings), source: .face)
        }
    }

    static func findingsFromBarcodes(_ observations: [BarcodeObservation], settings: RedactSettings, label: String = "二维码") -> [Finding] {
        observations.enumerated().map { i, o in
            Finding(id: "barcode-\(i)", kind: .barcode, label: label, text: "二维码 #\(i + 1)", rect: o.rect, lineIndex: -1, enabled: shouldAutoEnableKind(.barcode, settings: settings), source: .barcode)
        }
    }

    // MARK: - Geometry helpers

    static func sameHorizontalRow(_ a: PixelRect, _ b: PixelRect) -> Bool {
        let maxH = max(a.height, b.height, 10)
        let minH = max(6, min(a.height, b.height))
        if abs(a.midY - b.midY) <= maxH * 0.72 { return true }
        let overlapY = min(a.maxY, b.maxY) - max(a.y, b.y)
        return overlapY >= minH * 0.45
    }

    // MARK: - 2. Stitched horizontal rows

    static func collectStitchedRowHits(lines: [TextLine], settings: RedactSettings) -> [Finding] {
        var out: [Finding] = []
        // group lines into horizontal rows
        var rows: [[Int]] = []
        for i in lines.indices {
            var placed = false
            for r in rows.indices {
                if let first = rows[r].first, sameHorizontalRow(lines[first].rect, lines[i].rect) {
                    rows[r].append(i)
                    placed = true
                    break
                }
            }
            if !placed { rows.append([i]) }
        }
        for row in rows where row.count > 1 {
            let sorted = row.sorted { lines[$0].rect.x < lines[$1].rect.x }
            // split into clusters when horizontal gap > 18*maxH or < -1.5*maxH
            var clusters: [[Int]] = []
            var cur: [Int] = [sorted[0]]
            for idx in sorted.dropFirst() {
                let prev = lines[cur.last!]
                let curLine = lines[idx]
                let maxH = max(prev.rect.height, curLine.rect.height, 10)
                let gap = curLine.rect.x - prev.rect.maxX
                if gap > 18 * maxH || gap < -1.5 * maxH {
                    clusters.append(cur)
                    cur = [idx]
                } else {
                    cur.append(idx)
                }
            }
            clusters.append(cur)
            for cluster in clusters where cluster.count > 1 {
                // join with single spaces; track UTF-16 offset of each line start
                var stitched = ""
                var lineStartOffsets: [Int] = []
                for (k, li) in cluster.enumerated() {
                    lineStartOffsets.append((stitched as NSString).length)
                    stitched += lines[li].text
                    if k < cluster.count - 1 { stitched += " " }
                }
                let hits = Rules.matchRules(line: stitched)
                for (hi, hit) in hits.enumerated() {
                    // find which source line the hit starts in
                    var srcLine = cluster[0]
                    var localStart = hit.start
                    for (k, li) in cluster.enumerated() {
                        let startOff = lineStartOffsets[k]
                        let endOff = startOff + (lines[li].text as NSString).length
                        if hit.start >= startOff && hit.start < endOff {
                            srcLine = li
                            localStart = hit.start - startOff
                            break
                        }
                    }
                    let line = lines[srcLine]
                    guard let rect = OCR.estimateRect(line: line, start: localStart, end: localStart + (hit.text as NSString).length, prep: currentPrep) else { continue }
                    out.append(Finding(id: "row-\(cluster[0])-\(hi)-\(srcLine)-\(localStart)", kind: hit.kind, label: hit.label, text: hit.text, rect: rect, lineIndex: srcLine, enabled: shouldAutoEnableKind(hit.kind, settings: settings), source: .rule))
                }
            }
        }
        return out
    }

    // MARK: - 3. Cross-box label-value pairing

    private static func firstMatch(_ re: NSRegularExpression, in s: String) -> NSTextCheckingResult? {
        let ns = s as NSString
        return re.firstMatch(in: s, options: [], range: NSRange(location: 0, length: ns.length))
    }

    static func collectCrossBoxHits(lines: [TextLine], settings: RedactSettings) -> [Finding] {
        var out: [Finding] = []
        for (i, line) in lines.enumerated() {
            let text = line.text.trimmingCharacters(in: .whitespaces)
            let isNameLabel = firstMatch(Rules.nameLabelOnlyRE, in: text) != nil
            let isBirthLabel = firstMatch(Rules.birthLabelOnlyRE, in: text) != nil
            let isAddrLabel = firstMatch(Rules.addressLabelOnlyRE, in: text) != nil
            guard isNameLabel || isBirthLabel || isAddrLabel else { continue }
            let labelRect = line.rect
            let maxH = max(labelRect.height, 10)
            let hasColon = text.contains(":") || text.contains("：")
            var best: (j: Int, score: CGFloat, kind: String)? = nil
            for (j, other) in lines.enumerated() where j != i {
                let o = other.rect
                // same row, to the right
                if sameHorizontalRow(labelRect, o) {
                    let dxRight = o.x - (labelRect.x + labelRect.width * 0.6)
                    let limit = hasColon ? 20 * maxH : 12 * maxH
                    if dxRight >= -0.4 * maxH && dxRight <= limit {
                        let dyRow = abs(o.midY - labelRect.midY)
                        let score = max(0, dxRight) + dyRow * 2
                        if best == nil || score < best!.score { best = (j, score, "right") }
                    }
                }
                // stacked directly below (only when label ends with a colon)
                if hasColon {
                    let dyBelow = o.y - labelRect.maxY
                    let dxAlign = abs(o.x - labelRect.x)
                    if dyBelow >= -0.2 * maxH && dyBelow <= 1.3 * maxH && dxAlign <= 2.5 * maxH {
                        let score = 500 + dyBelow + dxAlign
                        if best == nil || score < best!.score { best = (j, score, "below") }
                    }
                }
            }
            guard let b = best else { continue }
            let valueLine = lines[b.j]
            let valueText = valueLine.text.trimmingCharacters(in: .whitespaces)
            if isNameLabel {
                let cleaned = Rules.cleanLabeledNameValue(valueText)
                guard Rules.isPlausibleLabeledName(cleaned, hasExplicitSep: true, hasColon: hasColon) else { continue }
                guard let rect = OCR.estimateRect(line: valueLine, start: 0, end: (valueLine.text as NSString).length, prep: currentPrep) else { continue }
                out.append(Finding(id: "xb-name-\(i)-\(b.j)", kind: .name, label: "姓名", text: cleaned, rect: rect, lineIndex: b.j, enabled: shouldAutoEnableKind(.name, settings: settings), source: .rule))
            } else if isBirthLabel {
                guard let m = firstMatch(Rules.birthDateValueRE, in: valueText) else { continue }
                let value = (valueText as NSString).substring(with: m.range(at: 1))
                guard let rect = OCR.estimateRect(line: valueLine, start: 0, end: (valueLine.text as NSString).length, prep: currentPrep) else { continue }
                out.append(Finding(id: "xb-birth-\(i)-\(b.j)", kind: .birthDate, label: "出生日期", text: value, rect: rect, lineIndex: b.j, enabled: shouldAutoEnableKind(.birthDate, settings: settings), source: .rule))
            } else if isAddrLabel {
                guard Rules.isPlausibleAddressValue(valueText) else { continue }
                guard let rect = OCR.estimateRect(line: valueLine, start: 0, end: (valueLine.text as NSString).length, prep: currentPrep) else { continue }
                out.append(Finding(id: "xb-addr-\(i)-\(b.j)", kind: .address, label: "地址", text: valueText, rect: rect, lineIndex: b.j, enabled: shouldAutoEnableKind(.address, settings: settings), source: .rule))
            }
        }
        // phone-adjacent names
        for (i, line) in lines.enumerated() {
            let phoneRe = try! NSRegularExpression(pattern: #"(?<!\d)(?:\+?86[-\s]?)?1[3-9]\d(?:[-\s]?\d{4}|[-\s]?[*•]{4})[-\s]?\d{4}(?![\dXx])"#)
            guard firstMatch(phoneRe, in: line.text) != nil else { continue }
            let maxH = max(line.rect.height, 10)
            for (j, other) in lines.enumerated() where j != i {
                guard sameHorizontalRow(line.rect, other.rect) else { continue }
                let nameText = other.text.trimmingCharacters(in: .whitespaces)
                guard Rules.isPlausibleChineseName(nameText) else { continue }
                let gapLeft = line.rect.x - other.rect.maxX
                let gapRight = other.rect.x - line.rect.maxX
                let okLeft = gapLeft >= -0.4 * maxH && gapLeft <= 6 * maxH
                let okRight = gapRight >= -0.4 * maxH && gapRight <= 4 * maxH
                guard okLeft || okRight else { continue }
                guard let rect = OCR.estimateRect(line: other, start: 0, end: (other.text as NSString).length, prep: currentPrep) else { continue }
                out.append(Finding(id: "xb-phone-name-\(i)-\(j)", kind: .name, label: "姓名", text: nameText, rect: rect, lineIndex: j, enabled: shouldAutoEnableKind(.name, settings: settings), source: .rule))
            }
        }
        return out
    }

    // MARK: - 4. ID-card spatial layout (spec §6)

    struct IdCardLayout {
        var idLineIdx: Int?
        var genderLineIdx: Int?
        var genderLineSet: [Int]
        var firstBirthIdx: Int?
        var birthLineSet: [Int]
        var birthMaxBottomY: CGFloat
        var addrAnchorIdx: Int?
    }

    static func analyzeIdCardStructure(lines: [TextLine]) -> IdCardLayout? {
        let texts = lines.map { $0.text }
        let nonIdForm = try! NSRegularExpression(pattern: #"(?:备案表|验证报告|简历|申请表|报名表|在线验证码|证书编号|入学日期|毕\s*[（(]?结[)）]?\s*业|准考证|成绩单)"#)
        if texts.contains(where: { firstMatch(nonIdForm, in: $0) != nil }) { return nil }
        let eduRe = try! NSRegularExpression(pattern: #"(?:学历|学籍|学校名称|院校|专业|学制|层次)"#)
        if texts.filter({ firstMatch(eduRe, in: $0) != nil }).count >= 2 { return nil }
        let portalRe = try! NSRegularExpression(pattern: #"^(?:首页|主页|公告|公示公告|通知公告|考试咨询|新闻中心|登录|注册|退出|常见问答|更多|返回)$"#)
        if texts.filter({ firstMatch(portalRe, in: $0) != nil }).count >= 2 { return nil }

        var idLineIdx: Int? = nil
        var genderLineIdx: Int? = nil
        var firstBirthIdx: Int? = nil
        var addrAnchorIdx: Int? = nil
        for (i, t) in texts.enumerated() {
            if idLineIdx == nil {
                if t.contains("公民身份号码") { idLineIdx = i }
                else if let m = try? NSRegularExpression(pattern: #"(?<!\d)\d{6}[-\s]?\d{8}[-\s]?\d{3}[\dXx](?!\d)"#),
                        let hit = firstMatch(m, in: t) {
                    let v = (t as NSString).substring(with: hit.range)
                    if Rules.cnIdOk(v) { idLineIdx = i }
                    else {
                        // plausible birth-date digits inside the number
                        let digits = v.filter { $0.isNumber }
                        if digits.count >= 14 {
                            let y = Int(String(digits.dropFirst(6).prefix(4))) ?? 0
                            let mo = Int(String(digits.dropFirst(10).prefix(2))) ?? 0
                            let d = Int(String(digits.dropFirst(12).prefix(2))) ?? 0
                            if (1900...2035).contains(y) && (1...12).contains(mo) && (1...31).contains(d) { idLineIdx = i }
                        }
                    }
                }
            }
            if genderLineIdx == nil {
                if let re = try? NSRegularExpression(pattern: #"(?:性\s*别|民\s*族)"#), firstMatch(re, in: t) != nil { genderLineIdx = i }
                else if let re = try? NSRegularExpression(pattern: #"^(?:男|女)\s+[\u4e00-\u9fa5]{1,5}$"#), firstMatch(re, in: t) != nil { genderLineIdx = i }
                else if let re = try? NSRegularExpression(pattern: #"^别\s*(?:男|女)"#), firstMatch(re, in: t) != nil { genderLineIdx = i }
            }
            if firstBirthIdx == nil {
                if t.contains("出生") { firstBirthIdx = i }
                else if let re = try? NSRegularExpression(pattern: #"\d{4}\s*年\s*\d{1,2}\s*月|\d{1,2}\s*月\s*\d{1,2}\s*日"#), firstMatch(re, in: t) != nil { firstBirthIdx = i }
                else if firstMatch(Rules.pureDateTextRE, in: t.trimmingCharacters(in: .whitespaces)) != nil { firstBirthIdx = i }
            }
            if addrAnchorIdx == nil {
                if let re = try? NSRegularExpression(pattern: #"住\s*址"#), firstMatch(re, in: t) != nil { addrAnchorIdx = i }
            }
        }
        var anchorCount = 0
        if idLineIdx != nil { anchorCount += 1 }
        if genderLineIdx != nil { anchorCount += 1 }
        if firstBirthIdx != nil { anchorCount += 1 }
        if addrAnchorIdx != nil { anchorCount += 1 }
        guard anchorCount >= 2 && (idLineIdx != nil || genderLineIdx != nil) else { return nil }

        // gender set: boxes on the same row as the gender line (except the ID line)
        var genderSet: [Int] = []
        if let g = genderLineIdx {
            genderSet = lines.indices.filter { $0 != idLineIdx && sameHorizontalRow(lines[g].rect, lines[$0].rect) }
        }
        // birth set: same-row boxes
        var birthSet: [Int] = []
        if let b = firstBirthIdx {
            birthSet = lines.indices.filter { sameHorizontalRow(lines[b].rect, lines[$0].rect) }
        }
        let birthMaxBottomY: CGFloat = birthSet.map { lines[$0].rect.maxY }.max() ?? 0
        // reject horizontal table headers
        if let b = firstBirthIdx, let g = genderLineIdx {
            if lines[b].rect.y <= lines[g].rect.y + lines[g].rect.height * 0.4 { return nil }
        }
        return IdCardLayout(idLineIdx: idLineIdx, genderLineIdx: genderLineIdx, genderLineSet: genderSet, firstBirthIdx: firstBirthIdx, birthLineSet: birthSet, birthMaxBottomY: birthMaxBottomY, addrAnchorIdx: addrAnchorIdx)
    }

    static func collectIdCardLayoutHits(lines: [TextLine], layout: IdCardLayout, settings: RedactSettings) -> [Finding] {
        var out: [Finding] = []
        // 1. ID number forced
        if let idIdx = layout.idLineIdx {
            let t = lines[idIdx].text
            if let re = try? NSRegularExpression(pattern: #"(?<!\d)\d{6}[-\s]?\d{8}[-\s]?\d{3}[\dXx](?!\d)"#),
               let m = firstMatch(re, in: t) {
                let value = (t as NSString).substring(with: m.range)
                if let rect = OCR.estimateRect(line: lines[idIdx], start: m.range.location, end: m.range.location + m.range.length, prep: currentPrep) {
                    out.append(Finding(id: "idcard-num-\(idIdx)", kind: .idCard, label: "身份证", text: value, rect: rect, lineIndex: idIdx, enabled: true, source: .rule))
                }
            }
        }
        // reference heights
        let anchorHeights: [CGFloat] = [layout.idLineIdx, layout.genderLineIdx, layout.firstBirthIdx].compactMap { $0.map { lines[$0].rect.height } }
        let refH = max(12, anchorHeights.sorted().dropFirst(anchorHeights.count / 2).first ?? 12)
        // 2. name rows: band directly above gender/birth
        let upperFieldY: CGFloat
        if let g = layout.genderLineIdx { upperFieldY = lines[g].rect.y }
        else if let b = layout.firstBirthIdx { upperFieldY = lines[b].rect.y }
        else { upperFieldY = lines[layout.idLineIdx ?? 0].rect.y }
        let rowStep: CGFloat
        if let g = layout.genderLineIdx, let b = layout.firstBirthIdx {
            rowStep = min(max(abs(lines[b].rect.y - lines[g].rect.y), 1.4 * refH), 3.5 * refH)
        } else { rowStep = 2.4 * refH }
        let cardLeftX = [layout.idLineIdx, layout.genderLineIdx, layout.firstBirthIdx].compactMap { $0.map { lines[$0].rect.x } }.min() ?? 0
        // noisy name label?
        func isNoisyIdNameLabel(_ t: String) -> Bool {
            let trimmed = t.trimmingCharacters(in: .whitespaces)
            if trimmed.count <= 7 && firstMatch(Rules.nameLabelOnlyRE, in: trimmed) != nil { return true }
            if trimmed == "姓" || trimmed == "名" { return true }
            if trimmed.range(of: #"[姓生娃].{0,3}名"#, options: .regularExpression) != nil { return true }
            return false
        }
        var nameLabelLine: Int? = nil
        for (i, line) in lines.enumerated() where isNoisyIdNameLabel(line.text) { nameLabelLine = i; break }
        let nameMinCy: CGFloat
        if let nl = nameLabelLine { nameMinCy = lines[nl].rect.y - 0.9 * refH }
        else { nameMinCy = upperFieldY - rowStep * 1.9 }
        for (i, line) in lines.enumerated() {
            let cy = line.rect.midY
            guard cy >= nameMinCy && cy < upperFieldY else { continue }
            guard line.rect.x >= cardLeftX - refH && line.rect.x <= cardLeftX + 14 * refH else { continue }
            if let nl = nameLabelLine, !sameHorizontalRow(lines[nl].rect, line.rect) { continue }
            if let name = extractIdCardNameFinding(line: line) {
                out.append(Finding(id: "idcard-name-\(i)", kind: .name, label: "姓名", text: name.text, rect: name.rect, lineIndex: i, enabled: shouldAutoEnableKind(.name, settings: settings), source: .rule))
            }
        }
        // 3. birth rows
        for i in layout.birthLineSet {
            var t = lines[i].text
            t = t.replacingOccurrences(of: #"^(?:出生|出生日期)\s*[:：]?\s*"#, with: "", options: .regularExpression)
            let v = t.trimmingCharacters(in: .whitespaces)
            guard !v.isEmpty, v != "出", v != "生", v.contains(where: { $0.isNumber }) else { continue }
            if let rect = OCR.estimateRect(line: lines[i], start: 0, end: (lines[i].text as NSString).length, prep: currentPrep) {
                out.append(Finding(id: "idcard-birth-\(i)", kind: .birthDate, label: "出生日期", text: v, rect: rect, lineIndex: i, enabled: shouldAutoEnableKind(.birthDate, settings: settings), source: .rule))
            }
        }
        // 4. address rows
        let addrStartTopY: CGFloat
        if layout.birthMaxBottomY > 0 { addrStartTopY = layout.birthMaxBottomY }
        else if let g = layout.genderLineIdx { addrStartTopY = lines[g].rect.maxY + 2.1 * lines[g].rect.height }
        else { addrStartTopY = upperFieldY }
        let idTopY: CGFloat = layout.idLineIdx.map { lines[$0].rect.y } ?? CGFloat.greatestFiniteMagnitude
        for (i, line) in lines.enumerated() {
            let cy = line.rect.midY
            let lineH = line.rect.height
            guard cy > addrStartTopY && cy < idTopY - 0.25 * lineH else { continue }
            var t = line.text
            t = t.replacingOccurrences(of: #"^(?:住址|址)\s*[:：]?\s*"#, with: "", options: .regularExpression)
            let v = t.trimmingCharacters(in: .whitespaces)
            guard v.count >= 2, v != "住" else { continue }
            if firstMatch(Rules.pureDateTextRE, in: v) != nil { continue }
            if let re = try? NSRegularExpression(pattern: #"^(?:公民身份号码|性别|民族|出生|签发机关|有效期限)"#), firstMatch(re, in: v) != nil { continue }
            if let rect = OCR.estimateRect(line: line, start: 0, end: (line.text as NSString).length, prep: currentPrep) {
                out.append(Finding(id: "idcard-addr-\(i)", kind: .address, label: "地址", text: v, rect: rect, lineIndex: i, enabled: shouldAutoEnableKind(.address, settings: settings), source: .rule))
            }
        }
        return out
    }

    private static func extractIdCardNameFinding(line: TextLine) -> (text: String, rect: PixelRect)? {
        var t = line.text
        // strip leading non-Han / 姓/名 label
        t = t.replacingOccurrences(of: #"^[^\u4e00-\u9fa5·•‧・]+"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"^(?:姓\s*名|姓|名)\s*"#, with: "", options: .regularExpression)
        guard !t.contains("中华人民") && !t.contains("共和国") && !t.contains("居民身份证") && !t.contains("签发") && !t.contains("有效") && !t.contains("性别") && !t.contains("民族") && !t.contains("出生") && !t.contains("住址") else { return nil }
        guard let re = try? NSRegularExpression(pattern: #"[\u4e00-\u9fa5·•‧・]{1,15}(?:\s+[\u4e00-\u9fa5·•‧・]{1,10}){0,2}"#),
              let m = re.firstMatch(in: t, options: [], range: NSRange(location: 0, length: (t as NSString).length)) else { return nil }
        let value = (t as NSString).substring(with: m.range)
        let compact = value.replacingOccurrences(of: " ", with: "")
        guard (2...15).contains(compact.count) else { return nil }
        // map back to the original line offsets (approximate: search the value in the line)
        let ns = line.text as NSString
        let loc = ns.range(of: value).location
        guard loc != NSNotFound else { return nil }
        guard let rect = OCR.estimateRect(line: line, start: loc, end: loc + (value as NSString).length, prep: currentPrep) else { return nil }
        return (value, rect)
    }

    // MARK: - 5. System NLP (spec §7)

    static func scanWithSystemNlp(lines: [TextLine], settings: RedactSettings) -> [Finding] {
        guard !lines.isEmpty else { return [] }
        var out: [Finding] = []
        // NSDataDetector address pass
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.address.rawValue) {
            let joined = lines.map { $0.text }.joined(separator: "\n")
            let ns = joined as NSString
            detector.enumerateMatches(in: joined, options: [], range: NSRange(location: 0, length: ns.length)) { match, _, _ in
                guard let match = match, match.resultType == .address else { return }
                guard let range = match.range as NSRange?, range.length >= 4 else { return }
                var value = ns.substring(with: range)
                // strip leading address label
                let labelRe = try! NSRegularExpression(pattern: #"^(?:收货地址|详细地址|家庭住址|居住地址|联系地址|通讯地址|通信地址|户籍地址|现住址|配送地址|住\s*址|地\s*址|Address)\s*[:：;；|丨]?\s*"#, options: .caseInsensitive)
                value = labelRe.stringByReplacingMatches(in: value, options: [], range: NSRange(location: 0, length: (value as NSString).length), withTemplate: "")
                let v = value.trimmingCharacters(in: .whitespaces)
                guard v.count >= 3, Rules.isPlausibleAddressValue(v) else { return }
                // intersect with OCR lines
                let utf16Start = range.location
                var acc = 0
                for (i, line) in lines.enumerated() {
                    let lineLen = (line.text as NSString).length + 1 // + newline
                    if utf16Start >= acc && utf16Start < acc + lineLen {
                        let localStart = max(0, utf16Start - acc)
                        let localEnd = min((line.text as NSString).length, localStart + (v as NSString).length)
                        if let rect = OCR.estimateRect(line: line, start: localStart, end: localEnd, prep: currentPrep) {
                            out.append(Finding(id: "nlp-\(i)-\(localStart)", kind: .address, label: "地址", text: v, rect: rect, lineIndex: i, enabled: shouldAutoEnableKind(.address, settings: settings), source: .rule))
                        }
                        break
                    }
                    acc += lineLen
                }
            }
        }
        // NLTagger personal-name pass
        let joined = lines.map { $0.text }.joined(separator: "\n")
        let hasCJK = joined.contains { ("\u{4e00}"..."\u{9fa5}").contains($0) }
        let hasLatin = joined.contains { $0.isLetter && $0.isASCII }
        var languages: [String] = []
        if hasCJK { languages.append("zh-Hans") }
        if hasLatin { languages.append("en") }
        for lang in languages {
            let tagger = NLTagger(tagSchemes: [.nameType])
            tagger.string = joined
            tagger.setLanguage(NLLanguage(rawValue: lang), range: joined.startIndex..<joined.endIndex)
            tagger.enumerateTags(in: joined.startIndex..<joined.endIndex, unit: .word, scheme: .nameType, options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, tokenRange in
                guard tag == .personalName else { return true }
                let name = String(joined[tokenRange])
                // must lie entirely within one OCR line (UTF-16 offset)
                let utf16Start = tokenRange.lowerBound.utf16Offset(in: joined)
                var acc = 0
                for (i, line) in lines.enumerated() {
                    let lineLen = (line.text as NSString).length + 1
                    if utf16Start >= acc && utf16Start < acc + lineLen {
                        let localStart = max(0, utf16Start - acc)
                        let isCJK = name.contains { ("\u{4e00}"..."\u{9fa5}").contains($0) }
                        let ok = isCJK ? Rules.isPlausibleChineseName(name) : Rules.isPlausibleEnglishPersonalName(name)
                        guard ok else { return true }
                        let localEnd = min((line.text as NSString).length, localStart + (name as NSString).length)
                        if let rect = OCR.estimateRect(line: line, start: localStart, end: localEnd, prep: currentPrep) {
                            out.append(Finding(id: "nlp-\(i)-\(localStart)", kind: .name, label: "姓名", text: name, rect: rect, lineIndex: i, enabled: shouldAutoEnableKind(.name, settings: settings), source: .rule))
                        }
                        break
                    }
                    acc += lineLen
                }
                return true
            }
        }
        return out
    }

    // MARK: - 6. Multiline address continuations

    static func collectMultilineAddressContinuations(lines: [TextLine], findings: [Finding], settings: RedactSettings) -> [Finding] {
        var out: [Finding] = []
        let addressFindings = findings.filter { $0.kind == .address }
        for pass in 0..<2 {
            for f in addressFindings {
                guard f.lineIndex >= 0 && f.lineIndex < lines.count else { continue }
                let line = lines[f.lineIndex]
                let lineH = line.rect.height
                // look at later lines in y-order
                let later = lines.enumerated().filter { $0.offset > f.lineIndex }.sorted { $0.element.rect.y < $1.element.rect.y }
                for (j, next) in later {
                    let dy = next.rect.y - line.rect.maxY
                    guard dy <= 1.45 * lineH && dy >= -0.35 * lineH else { continue }
                    let dx = abs(next.rect.x - line.rect.x)
                    guard dx <= max(0.75 * line.rect.width, 5.5 * lineH) else { continue }
                    guard Rules.isAddressContinuation(next.text) else { continue }
                    // only extend once per pass per finding
                    let id = "addr-cont-\(f.lineIndex)-\(pass)-\(j)"
                    if out.contains(where: { $0.id == id }) { continue }
                    if let rect = OCR.estimateRect(line: next, start: 0, end: (next.text as NSString).length, prep: currentPrep) {
                        out.append(Finding(id: id, kind: .address, label: "地址", text: next.text.trimmingCharacters(in: .whitespaces), rect: rect, lineIndex: j, enabled: shouldAutoEnableKind(.address, settings: settings), source: .rule))
                    }
                    break
                }
            }
        }
        return out
    }

    // MARK: - 7. Dedupe (spec §5.1)

    static func dedupe(_ findings: [Finding]) -> [Finding] {
        var kept: [Finding] = []
        for f in findings {
            guard kept.count < maxFindings else { break }
            var dupIndex: Int? = nil
            var upgrade = false
            for (k, o) in kept.enumerated() {
                if f.kind == .manual || o.kind == .manual { continue }
                let near = abs(f.rect.x - o.rect.x) < 6 && abs(f.rect.y - o.rect.y) < 4
                    && abs(f.rect.width - o.rect.width) < 12 && abs(f.rect.height - o.rect.height) < 6
                let sameLineOverlap = f.lineIndex >= 0 && f.lineIndex == o.lineIndex
                    && min(f.rect.maxX, o.rect.maxX) - max(f.rect.x, o.rect.x) >= min(f.rect.width, o.rect.width) * 0.85
                if near || sameLineOverlap {
                    dupIndex = k
                    // upgrade in place if the new one is better
                    if (f.enabled && !o.enabled) || (sameLineOverlap && f.rect.width > o.rect.width * 1.15) || (sameLineOverlap && f.enabled && f.rect.width >= o.rect.width) {
                        upgrade = true
                    }
                    break
                }
            }
            if let k = dupIndex {
                if upgrade {
                    kept[k].enabled = f.enabled
                    kept[k].kind = f.kind
                    kept[k].label = f.label
                    kept[k].text = f.text
                    kept[k].rect = f.rect
                }
                continue
            }
            kept.append(f)
        }
        return kept
    }

    static func enabledCount(_ findings: [Finding]) -> Int {
        findings.filter { $0.enabled }.count
    }
}
