// Rules.swift — deterministic privacy detection rules (spec §3).
// Ported from Redact lib/rules.ts. Matching runs on NSString (UTF-16) so offsets
// map 1:1 to Vision string ranges. Patterns are copied verbatim (JS/ICU regex).
import Foundation

enum Rules {
    // MARK: - Shared label alternations

    static let nameLabelsPattern = #"(?:校\s*[（(]?\s*院\s*[)）]?\s*长\s*姓\s*名|真实姓名|真實姓名|客户姓名|客戶姓名|用户姓名|用戶姓名|持卡人(?:姓名)?|收\s*件\s*人|收\s*货\s*人|收\s*貨\s*人|寄\s*件\s*人|发\s*件\s*人|發\s*件\s*人|联\s*系\s*人|聯\s*絡\s*人|乘\s*机\s*人|乘\s*车\s*人|乘\s*客(?:姓名)?|入\s*住\s*人|预\s*订\s*人|就\s*诊\s*人|患\s*者(?:姓名)?|借\s*款\s*人|贷\s*款\s*人|申\s*请\s*人|被保险人|投\s*保\s*人|受\s*益\s*人|法定代表人|法\s*人(?:代表)?|车\s*主(?:姓名)?|机\s*主(?:姓名)?|开\s*户\s*人|付\s*款\s*人|收\s*款\s*人|签\s*收\s*人|姓[\s\u3000]*名|户[\s\u3000]*名)"#

    static let addrLabelsPattern = #"(?:收\s*货\s*地\s*址|详\s*细\s*地\s*址|家\s*庭\s*住\s*址|居\s*住\s*地\s*址|联\s*系\s*地\s*址|通\s*讯\s*地\s*址|通\s*信\s*地\s*址|户\s*籍\s*地\s*址|现\s*住\s*址|注\s*册\s*地\s*址|办\s*公\s*地\s*址|配\s*送\s*地\s*址|门\s*牌\s*号|住[\s\u3000]*址|地[\s\u3000]*址|\bAddress\b)"#

    // MARK: - Label-only / value regexes (cross-box pairing, ID-card pass, §3.4)

    static let pureDateTextRE = try! NSRegularExpression(
        pattern: #"^(?:出\s*生(?:\s*日\s*期)?\s*[:：︰∶]?\s*)?(?:\d{2,4}\s*(?:年|[-/.])\s*\d{1,2}\s*(?:月|[-/.])\s*\d{1,2}\s*日?|\d{4}\s*年(?:\s*\d{1,2}\s*月)?|\d{1,2}\s*月(?:\s*\d{1,2}\s*日)?|\d{1,2}\s*日)$"#)
    static let nameLabelOnlyRE = try! NSRegularExpression(
        pattern: #"^(?:校\s*[（(]?\s*院\s*[)）]?\s*长\s*姓\s*名|真实姓名|真實姓名|客户姓名|客戶姓名|用户姓名|用戶姓名|持卡人(?:姓名)?|收\s*件\s*人|收\s*货\s*人|收\s*貨\s*人|寄\s*件\s*人|发\s*件\s*人|發\s*件\s*人|联\s*系\s*人|聯\s*絡\s*人|乘\s*机\s*人|乘\s*车\s*人|乘\s*客(?:姓名)?|入\s*住\s*人|预\s*订\s*人|就\s*诊\s*人|患\s*者(?:姓名)?|借\s*款\s*人|贷\s*款\s*人|申\s*请\s*人|被保险人|投\s*保\s*人|受\s*益\s*人|法定代表人|法\s*人(?:代表)?|车\s*主(?:姓名)?|机\s*主(?:姓名)?|开\s*户\s*人|付\s*款\s*人|收\s*款\s*人|签\s*收\s*人|姓\s*名|户\s*名|Full\s+Name|Real\s+Name|Recipient|Cardholder|Passenger|Applicant|Name)\s*[:：︰∶;；|丨]?$"#,
        options: .caseInsensitive)
    static let birthLabelOnlyRE = try! NSRegularExpression(
        pattern: #"^(?:出\s*生\s*日\s*期|出\s*生\s*年\s*月(?:\s*日)?|生\s*日|出\s*生|Date\s+of\s+Birth|Birth\s*Date|DOB)\s*[:：︰∶;；|丨]?$"#,
        options: .caseInsensitive)
    static let birthDateValueRE = try! NSRegularExpression(
        pattern: #"((?:19|20)\d{2}\s*(?:年|[-/.])\s*\d{1,2}\s*(?:月|[-/.])\s*\d{1,2}\s*日?|(?:19|20)\d{2}\s*(?:年|[-/.])\s*\d{1,2}\s*月?|(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])|\d{1,2}\s*[-/.]\s*\d{1,2}\s*[-/.]\s*(?:19|20)\d{2}|\d{1,2}\s+[A-Za-z]{3,9}\s+(?:19|20)\d{2}|[A-Za-z]{3,9}\s+\d{1,2},?\s+(?:19|20)\d{2})"#)
    static let addressLabelOnlyRE = try! NSRegularExpression(
        pattern: #"^(?:收\s*货\s*地\s*址|收\s*貨\s*地\s*址|详\s*细\s*地\s*址|詳\s*細\s*地\s*址|家\s*庭\s*住\s*址|居\s*住\s*地\s*址|联\s*系\s*地\s*址|聯\s*絡\s*地\s*址|通\s*讯\s*地\s*址|通\s*訊\s*地\s*址|通\s*信\s*地\s*址|户\s*籍\s*地\s*址|现\s*住\s*址|注\s*册\s*地\s*址|办\s*公\s*地\s*址|配\s*送\s*地\s*址|门\s*牌\s*号|住\s*址|地\s*址|Address)\s*[:：︰∶;；|丨]?$"#,
        options: .caseInsensitive)

    // MARK: - Validators

    static func cnIdOk(_ raw: String) -> Bool {
        let digits = raw.uppercased().filter { $0.isNumber || $0 == "X" }
        guard digits.count == 18 else { return false }
        let chars = Array(digits)
        guard chars[0..<17].allSatisfy({ $0.isNumber }) else { return false }
        guard let prov = Int(String(chars[0..<2])), RedactData.cnProvinces.contains(String(format: "%02d", prov)) else { return false }
        let year = Int(String(chars[6..<10])) ?? 0
        let month = Int(String(chars[10..<12])) ?? 0
        let day = Int(String(chars[12..<14])) ?? 0
        guard (1900...2035).contains(year), (1...12).contains(month), (1...31).contains(day) else { return false }
        var sum = 0
        for i in 0..<17 { sum += (Int(String(chars[i])) ?? 0) * RedactData.cnIdWeights[i] }
        let check = Array(RedactData.cnIdCheck)
        return chars[17] == check[sum % 11]
    }

    static func luhnOk(_ raw: String) -> Bool {
        let digits = raw.compactMap { $0.wholeNumberValue }
        guard (16...19).contains(digits.count) else { return false }
        var sum = 0
        for (i, d) in digits.reversed().enumerated() {
            var v = d
            if i % 2 == 1 {
                v *= 2
                if v > 9 { v -= 9 }
            }
            sum += v
        }
        return sum % 10 == 0
    }

    static let uiPromptNoiseRE = try! NSRegularExpression(
        pattern: #"(?:不能为空|未填写|请填写|请输入|请选择|填写|输入|不正确|不一致|错误|格式|必填|选填|认证|验证|查询|修改|管理|列表|详情|说明|如下|一致|相同|设置|号码|手机|电话|身份证|证件|首页|主页|公告|公示|咨询|通知|新闻|简章|问答|报名|成绩|准考证|考试|登录|注册|退出|指南|服务大厅|个人中心|操作|状态|类型|有效期|版权|备案)"#)
    static let trailingFieldSplitRE = try! NSRegularExpression(
        pattern: #"\s+(?:性\s*别|民\s*族|出\s*生(?:\s*日\s*期)?|住\s*址|地\s*址|电\s*话|手\s*机|身\s*份\s*证|公\s*民\s*身\s*份|证\s*件(?:\s*号\s*码)?|卡\s*号|年\s*龄|籍\s*贯|户\s*籍|签\s*发|有\s*效\s*期|邮\s*编|邮\s*箱|部\s*门|职\s*位|院\s*校|学\s*校|层\s*次|专\s*业|学\s*制|学\s*号|班\s*级)(?:[\s:：︰∶]|$).*$"#)

    static func cleanLabeledNameValue(_ raw: String) -> String {
        let ns = raw as NSString
        let range = NSRange(location: 0, length: ns.length)
        var v = trailingFieldSplitRE.stringByReplacingMatches(in: raw, options: [], range: range, withTemplate: "")
        v = v.trimmingCharacters(in: .whitespaces)
        // trim leading/trailing punctuation
        let punct = CharacterSet(charactersIn: ".,，。:：;；!！?？、~～-—_'\"`|/\\([（>》")
        while let c = v.first, punct.contains(c.unicodeScalars.first!) { v.removeFirst() }
        while let c = v.last, punct.contains(c.unicodeScalars.first!) { v.removeLast() }
        return v.trimmingCharacters(in: .whitespaces)
    }

    static func isPlausibleChineseName(_ raw: String) -> Bool {
        let compact = raw.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{3000}", with: "")
        let chars = Array(compact)
        guard (2...15).contains(chars.count) else { return false }
        if RedactData.nonNameWords.contains(compact) { return false }
        let ns = compact as NSString
        if uiPromptNoiseRE.firstMatch(in: compact, options: [], range: NSRange(location: 0, length: ns.length)) != nil { return false }
        // ethnic-minority middle-dot name
        if let re = try? NSRegularExpression(pattern: #"^[\u4e00-\u9fa5]{2,7}[·•‧・][\u4e00-\u9fa5]{2,7}$"#),
           re.firstMatch(in: compact, options: [], range: NSRange(location: 0, length: ns.length)) != nil { return true }
        // length 4 without a real compound surname -> reject
        if chars.count == 4 {
            let first2 = String(chars[0..<2])
            if !RedactData.compoundSurnames.contains(first2) { return false }
        }
        guard (2...4).contains(chars.count) else { return false }
        guard chars.allSatisfy({ ("\u{4e00}"..."\u{9fa5}").contains($0) }) else { return false }
        // must start with a surname
        if chars.count >= 3 {
            let first2 = String(chars[0..<2])
            if RedactData.compoundSurnames.contains(first2) {
                // compound surname ok
            } else if RedactData.singleSurnames.contains(chars[0]) {
                // single surname ok
            } else { return false }
        } else {
            if !RedactData.singleSurnames.contains(chars[0]) { return false }
        }
        if let last = chars.last, RedactData.badNameEndings.contains(last) { return false }
        // reject 2-char reduplication (谢谢/看看/刚刚)
        if chars.count == 2 && chars[0] == chars[1] { return false }
        return true
    }

    static func isPlausibleLabeledName(_ raw: String, hasExplicitSep: Bool, hasColon: Bool = false) -> Bool {
        let v = cleanLabeledNameValue(raw)
        guard !v.isEmpty else { return false }
        let ns = v as NSString
        if uiPromptNoiseRE.firstMatch(in: v, options: [], range: NSRange(location: 0, length: ns.length)) != nil { return false }
        if RedactData.nonNameWords.contains(v.replacingOccurrences(of: " ", with: "")) { return false }
        let placeholders = ["暂无", "未知", "无", "空", "未填", "无此项"]
        if placeholders.contains(v) || v.allSatisfy({ $0 == "-" }) || v.allSatisfy({ $0 == "/" }) { return false }
        if hasColon {
            if v.contains(":") || v.contains("：") { return false }
            let compact = v.replacingOccurrences(of: " ", with: "")
            return (1...24).contains(compact.count)
        }
        if hasExplicitSep {
            let compact = v.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{3000}", with: "")
            if let re = try? NSRegularExpression(pattern: #"^[\u4e00-\u9fa5·•‧・*]{1,15}(?:\s+[\u4e00-\u9fa5·•‧・*]{1,10}){0,2}$"#),
               re.firstMatch(in: v, options: [], range: NSRange(location: 0, length: ns.length)) != nil {
                if compact.contains("*") { return (2...10).contains(compact.count) }
                return isPlausibleChineseName(compact)
            }
            if let re = try? NSRegularExpression(pattern: #"^[A-Z][a-z]{1,14}(?:\s+[A-Z][a-z.]{1,14}){1,2}$"#),
               re.firstMatch(in: v, options: [], range: NSRange(location: 0, length: ns.length)) != nil { return true }
            if let re = try? NSRegularExpression(pattern: #"^[A-Za-z][A-Za-z0-9_.'\-\s]{0,28}[A-Za-z0-9.]$"#),
               re.firstMatch(in: v, options: [], range: NSRange(location: 0, length: ns.length)) != nil {
                let generic = ["Status", "Action", "Type", "Date", "Time", "Home", "Menu", "More", "Search"]
                if generic.contains(v) { return false }
                return true
            }
            if let re = try? NSRegularExpression(pattern: #"^[\u4e00-\u9fa5]{2,4}\s*[（(][^）)]{1,6}[)）]$"#),
               re.firstMatch(in: v, options: [], range: NSRange(location: 0, length: ns.length)) != nil {
                let stripped = v.replacingOccurrences(of: #"[(（][^）)]*[)）]"#, with: "", options: .regularExpression)
                return isPlausibleChineseName(stripped.trimmingCharacters(in: .whitespaces))
            }
            return false
        }
        // glued
        let compact = v.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{3000}", with: "")
        return isPlausibleChineseName(compact)
    }

    static func isPlausibleAddressValue(_ raw: String) -> Bool {
        let v = raw.trimmingCharacters(in: .whitespaces)
        guard v.count >= 3 else { return false }
        let ns = v as NSString
        if pureDateTextRE.firstMatch(in: v, options: [], range: NSRange(location: 0, length: ns.length)) != nil { return false }
        if v.count < 10, uiPromptNoiseRE.firstMatch(in: v, options: [], range: NSRange(location: 0, length: ns.length)) != nil { return false }
        if ["管理", "列表", "详情", "选择", "新增", "编辑", "默认", "暂无", "未知"].contains(v) { return false }
        return true
    }

    static func isAddressContinuation(_ raw: String) -> Bool {
        let t = raw.trimmingCharacters(in: .whitespaces)
        guard (2...44).contains(t.count) else { return false }
        let ns = t as NSString
        if pureDateTextRE.firstMatch(in: t, options: [], range: NSRange(location: 0, length: ns.length)) != nil { return false }
        let labelStart = try! NSRegularExpression(pattern: #"^(?:姓名|性别|民族|出生|住址|地址|公民身份号码|身份证|签发机关|有效期限|电话|手机|联系|收件人|寄件人|订单|编号|实付|合计|备注|邮编)"#)
        if labelStart.firstMatch(in: t, options: [], range: NSRange(location: 0, length: ns.length)) != nil { return false }
        // not a phone number
        if let re = try? NSRegularExpression(pattern: #"^(?:\+?86[-\s]?)?1[3-9]\d(?:[-\s]?\d{4}|[-\s]?[*•]{4})[-\s]?\d{4}$"#),
           re.firstMatch(in: t, options: [], range: NSRange(location: 0, length: ns.length)) != nil { return false }
        let tokens = ["号楼", "栋", "幢", "单元", "室", "层", "楼", "座", "号", "弄", "巷", "胡同", "路", "街", "大道", "大街", "道", "村", "镇", "乡", "街道", "组", "队", "屯", "社", "区", "县", "旗", "小区", "花园", "公寓", "大厦", "广场", "中心", "家园", "新村", "苑", "园", "城", "湾", "府", "庭", "院", "馆", "港"]
        if tokens.contains(where: { t.contains($0) }) { return true }
        if t.range(of: #"附\d"#, options: .regularExpression) != nil { return true }
        if let re = try? NSRegularExpression(pattern: #"^(?:[A-Za-z]-?)?\d{2,5}(?:[-\s]\d{1,4})?[室号层]?$"#),
           re.firstMatch(in: t, options: [], range: NSRange(location: 0, length: ns.length)) != nil { return true }
        return false
    }

    static func isPlausibleEnglishPersonalName(_ raw: String) -> Bool {
        let v = raw.trimmingCharacters(in: .whitespaces)
        guard (5...34).contains(v.count) else { return false }
        if RedactData.englishNonNames.contains(v.lowercased()) { return false }
        let ns = v as NSString
        guard let re = try? NSRegularExpression(pattern: #"^[A-Z][a-z]{1,14}(?:\s+[A-Z][a-z.]{1,14}){1,2}$"#) else { return false }
        return re.firstMatch(in: v, options: [], range: NSRange(location: 0, length: ns.length)) != nil
    }

    // MARK: - Rule definitions

    private struct RuleDef {
        var kind: FindingKind
        var label: String
        var pattern: String
        var options: NSRegularExpression.Options = []
        var group: Int = 0
        var priority: Int
        var transform: ((String) -> String)? = nil
        var validate: ((String) -> Bool)? = nil
    }

    private static var ruleDefs: [RuleDef] = {
        let nameLabels = nameLabelsPattern
        let addrLabels = addrLabelsPattern
        let birthPattern = #"(?:出[\s\u3000]*生[\s\u3000]*日[\s\u3000]*期|出[\s\u3000]*生[\s\u3000]*年[\s\u3000]*月(?:\s*日)?|生[\s\u3000]*日|出[\s\u3000]*生|\b(?:Date\s+of\s+Birth|Birth\s*Date|DOB)\b)[\s\u3000]*[:：︰∶;；|丨]?[\s\u3000]*((?:19|20)\d{2}\s*(?:年|[-/.])\s*\d{1,2}\s*(?:月|[-/.])\s*\d{1,2}\s*日?|(?:19|20)\d{2}\s*(?:年|[-/.])\s*\d{1,2}\s*月|(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])|\d{1,2}\s*[-/.]\s*\d{1,2}\s*[-/.]\s*(?:19|20)\d{2}|\d{1,2}\s+[A-Za-z]{3,9}\s+(?:19|20)\d{2}|[A-Za-z]{3,9}\s+\d{1,2},?\s+(?:19|20)\d{2})"#
        return [
            RuleDef(kind: .idCard, label: "身份证", pattern: #"(?<!\d)\d{6}[-\s]?\d{8}[-\s]?\d{3}[\dXx](?!\d)"#, priority: 95, validate: cnIdOk),
            RuleDef(kind: .idCard, label: "身份证", pattern: #"(?:公民身份号码|身份证号码|身份证号)\s*[:：]?\s*(\d{6}[-\s]?\d{8}[-\s]?\d{3}[\dXx])(?!\d)"#, group: 1, priority: 94),
            RuleDef(kind: .secret, label: "密码", pattern: #"(?:登录密码|交易密码|支付密码|初始密码|动态密码|Wi-?Fi密码|无线密码|密\s*码|口\s*令|\b(?:password|passwd|pwd)\b)\s*[:：︰∶]\s*([A-Za-z0-9!@#$%^&*_+\-=.~?]{4,32})"#, options: .caseInsensitive, group: 1, priority: 93, validate: { !["CHSI", "HTTP", "HTTPS", "HTML", "JSON", "NULL", "TRUE", "FALSE", "NONE"].contains($0.uppercased()) }),
            RuleDef(kind: .email, label: "邮箱", pattern: #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#, priority: 92),
            RuleDef(kind: .bankCard, label: "银行卡", pattern: #"(?<!\d)\d(?:[ -]?\d){15,18}(?!\d)"#, priority: 90, validate: luhnOk),
            RuleDef(kind: .otp, label: "验证码", pattern: #"(?:在线验证码|验证编码)\s*[:：︰∶]?\s*([A-Za-z0-9]{4}(?:[\s-]?[A-Za-z0-9]{4}){1,4})"#, group: 1, priority: 89),
            RuleDef(kind: .otp, label: "验证码", pattern: #"(?:验证码|校验码|动态码|确认码|\botp\b)[^\d]{0,8}(\d{4,8})(?!\d)"#, options: .caseInsensitive, group: 1, priority: 88),
            RuleDef(kind: .phone, label: "手机号", pattern: #"(?<!\d)(?:\+?86[-\s]?)?1[3-9]\d(?:[-\s]?\d{4}|[-\s]?[*•]{4})[-\s]?\d{4}(?![\dXx])"#, priority: 86),
            RuleDef(kind: .birthDate, label: "出生日期", pattern: birthPattern, options: .caseInsensitive, group: 1, priority: 85, transform: { $0.trimmingCharacters(in: .whitespaces) }),
            RuleDef(kind: .name, label: "姓名", pattern: nameLabels + #"[\s\u3000]*[:：︰∶;；|丨][\s\u3000]*([^\n]{1,36})"#, group: 1, priority: 85, transform: cleanLabeledNameValue, validate: { isPlausibleLabeledName($0, hasExplicitSep: true, hasColon: true) }),
            RuleDef(kind: .url, label: "网址", pattern: #"https?:\/\/[^\s\u3000-\u9fff]+"#, priority: 85),
            RuleDef(kind: .name, label: "姓名", pattern: #"\b(?:Full\s+Name|Real\s+Name|Cardholder|Recipient|Passenger|Applicant|Patient\s+Name|Name)\s*[:：︰∶]\s*([^\n,;]{1,32})"#, options: .caseInsensitive, group: 1, priority: 84, transform: { $0.trimmingCharacters(in: .whitespaces) }, validate: { isPlausibleLabeledName($0, hasExplicitSep: true, hasColon: true) }),
            RuleDef(kind: .name, label: "姓名", pattern: nameLabels + #"[ \t\u3000]+([^\n:：︰∶]{2,28})"#, group: 1, priority: 83, transform: cleanLabeledNameValue, validate: { isPlausibleLabeledName($0, hasExplicitSep: true, hasColon: false) }),
            RuleDef(kind: .ip, label: "IP 地址", pattern: #"(?<!\d)(?:\d{1,3}\.){3}\d{1,3}(?!\d)"#, priority: 82, validate: { v in v.split(separator: ".").compactMap({ Int($0) }).count == 4 && v.split(separator: ".").allSatisfy({ (Int($0) ?? 256) <= 255 }) }),
            RuleDef(kind: .address, label: "地址", pattern: addrLabels + #"[\s\u3000]*[:：︰∶;；|丨][\s\u3000]*([^\n]{3,64})"#, options: .caseInsensitive, group: 1, priority: 82, transform: { $0.trimmingCharacters(in: .whitespaces) }, validate: isPlausibleAddressValue),
            RuleDef(kind: .name, label: "姓名", pattern: #"姓[\s\u3000]*名([\u4e00-\u9fa5·•‧・]{2,12})"#, group: 1, priority: 81, validate: { isPlausibleLabeledName($0, hasExplicitSep: false, hasColon: false) }),
            RuleDef(kind: .address, label: "地址", pattern: addrLabels + #"[ \t\u3000]+([^\n:：︰∶]{4,64})"#, options: .caseInsensitive, group: 1, priority: 81, transform: { $0.trimmingCharacters(in: .whitespaces) }, validate: isPlausibleAddressValue),
            RuleDef(kind: .address, label: "地址", pattern: #"住\s*址([\u4e00-\u9fa5]{2,10}(?:省|自治区|市|自治州|区|县|旗|镇|乡|街道|路|街|村)[^\n]{1,50})"#, group: 1, priority: 81),
            RuleDef(kind: .name, label: "姓名", pattern: #"(^|[\s,，;；(（【])([\u4e00-\u9fa5·•]{2,4}(?:\s+[\u4e00-\u9fa5]{1,2})?)\s+(?:\+?86[-\s]?)?1[3-9]\d(?:[-\s]?\d{4}|[-\s]?[*•]{4})[-\s]?\d{4}"#, group: 2, priority: 80, validate: isPlausibleChineseName),
            RuleDef(kind: .name, label: "姓名", pattern: #"(?:\+?86[-\s]?)?1[3-9]\d(?:[-\s]?\d{4}|[-\s]?[*•]{4})[-\s]?\d{4}\s*[（(]?\s*([\u4e00-\u9fa5·•]{2,4})\s*[)）]?"#, group: 1, priority: 80, validate: isPlausibleChineseName),
            RuleDef(kind: .name, label: "姓名", pattern: #"(?:[（(]|向\s*|给\s*)(\*[\u4e00-\u9fa5]{1,3}|[\u4e00-\u9fa5]\*[\u4e00-\u9fa5]{0,2})(?:[)）]|\s*转账)"#, group: 1, priority: 79),
            RuleDef(kind: .phone, label: "电话", pattern: #"(?<!\d)0\d{2,3}[-\s]?\d{7,8}(?:[-\s]?\d{1,4})?(?!\d)"#, priority: 78),
            RuleDef(kind: .name, label: "姓名", pattern: #"([\u4e00-\u9fa5]{2,8})\s*(?:先生|女士|小姐|老师|医生|医师|教授|经理|总监|主任|律师|师傅|同学|同志)"#, group: 1, priority: 77, validate: isPlausibleChineseName),
            RuleDef(kind: .name, label: "姓名", pattern: #"(?:尊敬的|亲爱的|转账给|付款给|转给|发给|抄送给?|审批人|发起人|处理人|经办人|负责人|派送员|配送员|骑手)\s*[:：]?\s*([\u4e00-\u9fa5·•]{2,4})"#, group: 1, priority: 77, validate: isPlausibleChineseName),
            RuleDef(kind: .address, label: "地址", pattern: #"[\u4e00-\u9fa5]{2,8}(?:省|自治区|特别行政区|市|自治州|地区|区|县|旗)[\u4e00-\u9fa50-9A-Za-z\s\-·]{1,22}(?:路|街|大道|大街|道|巷|弄|胡同|镇|乡|村|街道|小区|花园|公寓|大厦|广场|中心|家园|新村|苑|园|号楼|栋|幢|单元|号|室)[\u4e00-\u9fa50-9A-Za-z\s\-·#号楼栋幢单元层室座]{0,26}"#, priority: 75, transform: { $0.trimmingCharacters(in: .whitespaces) }),
            RuleDef(kind: .address, label: "地址", pattern: #"[\u4e00-\u9fa5]{2,12}(?:路|街|大道|大街|巷|弄|胡同)\s*\d{1,5}\s*号[\u4e00-\u9fa50-9A-Za-z\s\-·#号楼栋幢单元层室座]{0,24}"#, priority: 74, transform: { $0.trimmingCharacters(in: .whitespaces) }),
            RuleDef(kind: .address, label: "地址", pattern: #"[\u4e00-\u9fa5]{2,14}(?:小区|花园|公寓|大厦|广场|中心|家园|新村|雅苑|景园|名苑|世纪城|国际|华府|首府|湾|院)\s*[A-Za-z0-9一二三四五六七八九十]{1,5}\s*(?:号楼|栋|幢|座|单元|期)[\u4e00-\u9fa50-9A-Za-z\s\-·#号楼栋幢单元层室座]{0,20}"#, priority: 74, transform: { $0.trimmingCharacters(in: .whitespaces) }),
            RuleDef(kind: .plate, label: "车牌", pattern: #"[京津沪渝冀豫云辽黑湘皖鲁新苏浙赣鄂桂甘晋蒙陕吉闽贵粤青藏川宁琼][·•-\s]?[A-Z][·•-\s]?[A-Z0-9]{5,6}"#, options: .caseInsensitive, priority: 70),
            RuleDef(kind: .code, label: "长数字", pattern: #"(?<!\d)\d(?:[ -]?\d){7,}(?!\d)"#, priority: 20, validate: { v in
                let ns = v as NSString
                let dateRe = try! NSRegularExpression(pattern: #"^\d{4}[-/]\d{1,2}[-/]\d{1,2}$"#)
                return dateRe.firstMatch(in: v, options: [], range: NSRange(location: 0, length: ns.length)) == nil
            }),
        ]
    }()

    // MARK: - matchRules

    /// Runs all rules on one OCR line. Offsets are UTF-16 into the raw line text.
    static func matchRules(line: String) -> [RuleHit] {
        let ns = line as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        var hits: [RuleHit] = []
        for def in ruleDefs {
            guard let re = try? NSRegularExpression(pattern: def.pattern, options: def.options) else { continue }
            var count = 0
            re.enumerateMatches(in: line, options: [], range: fullRange) { match, _, stop in
                guard let match = match else { return }
                count += 1
                if count > 200 { stop.pointee = true; return }
                let groupRange = def.group == 0 ? match.range : match.range(at: def.group)
                guard groupRange.location != NSNotFound, groupRange.length > 0 else { return }
                var value = ns.substring(with: groupRange)
                if let transform = def.transform { value = transform(value) }
                guard !value.isEmpty else { return }
                if let validate = def.validate, !validate(value) { return }
                // value offset inside the full match
                let matchText = ns.substring(with: match.range)
                let valueStartInMatch = (matchText as NSString).range(of: value).location
                let start: Int
                if valueStartInMatch != NSNotFound {
                    start = match.range.location + valueStartInMatch
                } else {
                    start = groupRange.location
                }
                hits.append(RuleHit(kind: def.kind, label: def.label, start: start, end: start + (value as NSString).length, text: value, priority: def.priority))
            }
        }
        return resolveOverlaps(hits)
    }

    /// Overlap resolution: sort by priority desc, start asc, length desc; keep a hit
    /// only if it does not overlap any kept hit; final list sorted by start asc.
    static func resolveOverlaps(_ hits: [RuleHit]) -> [RuleHit] {
        let sorted = hits.sorted {
            if $0.priority != $1.priority { return $0.priority > $1.priority }
            if $0.start != $1.start { return $0.start < $1.start }
            return ($0.end - $0.start) > ($1.end - $1.start)
        }
        var kept: [RuleHit] = []
        for h in sorted {
            let overlaps = kept.contains { $0.start < h.end && h.start < $0.end }
            if !overlaps { kept.append(h) }
        }
        return kept.sorted { $0.start < $1.start }
    }
}
