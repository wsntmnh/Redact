// I18n.swift — EN/CN string table (spec §14). System locale: zh* -> zh, else en.
import Foundation

enum I18n {
    enum Lang { case zh, en }

    static func resolve(_ setting: RedactSettings.Language) -> Lang {
        switch setting {
        case .zh: return .zh
        case .en: return .en
        case .system:
            let tag = Locale.current.language.languageCode?.identifier ?? ""
            return tag.hasPrefix("zh") ? .zh : .en
        }
    }

    static func t(_ key: String, _ lang: Lang) -> String {
        table[key]?[lang] ?? key
    }

    static func tf(_ key: String, _ lang: Lang, _ args: [String: String]) -> String {
        var s = t(key, lang)
        for (k, v) in args { s = s.replacingOccurrences(of: "{\(k)}", with: v) }
        return s
    }

    // key -> (zh, en)
    private static let table: [String: [Lang: String]] = [
        "app_name": [.zh: "隐码", .en: "Redact"],
        "close": [.zh: "关闭", .en: "Close"],
        "done": [.zh: "完成", .en: "Done"],
        "style_mosaic": [.zh: "马赛克", .en: "Mosaic"],
        "style_solid": [.zh: "纯色", .en: "Solid"],
        "style_blur": [.zh: "模糊", .en: "Blur"],
        "style_rainbow": [.zh: "彩虹", .en: "Rainbow"],
        "color_black": [.zh: "曜石黑", .en: "Obsidian Black"],
        "color_white": [.zh: "纯纸白", .en: "Paper White"],
        "color_gray": [.zh: "深空灰", .en: "Space Gray"],
        "color_indigo": [.zh: "隐私靛", .en: "Privacy Indigo"],
        "kind_phone": [.zh: "手机号 / 电话", .en: "Phone"],
        "kind_idCard": [.zh: "身份证号", .en: "ID number"],
        "kind_bankCard": [.zh: "银行卡号", .en: "Bank card"],
        "kind_email": [.zh: "电子邮箱", .en: "Email"],
        "kind_url": [.zh: "网址链接", .en: "URL"],
        "kind_ip": [.zh: "IP 地址", .en: "IP address"],
        "kind_code": [.zh: "长数字 / 单号", .en: "Long number / ID"],
        "kind_plate": [.zh: "车牌号码", .en: "License plate"],
        "kind_otp": [.zh: "验证码", .en: "Verification code"],
        "kind_secret": [.zh: "密码", .en: "Password"],
        "kind_name": [.zh: "姓名 / 称呼", .en: "Name"],
        "kind_birthDate": [.zh: "出生日期", .en: "Date of birth"],
        "kind_address": [.zh: "地址信息", .en: "Address"],
        "kind_face": [.zh: "人脸头像", .en: "Face"],
        "kind_barcode": [.zh: "二维码 / 条码", .en: "QR / barcode"],
        "kind_ai": [.zh: "AI 语义补充", .en: "AI semantic"],
        "kind_manual": [.zh: "手动框选", .en: "Manual box"],
        "kind_ai_medium": [.zh: "AI 疑似补充项（默认打码）", .en: "AI uncertain hints (auto-cover)"],
        "empty_subtitle": [.zh: "自动识别人脸、手机、证件与地址，全程设备本地打码", .en: "Auto-detects faces, phones, IDs & addresses 100% on-device"],
        "empty_share_tip": [.zh: "也可在系统「分享」面板直接选用隐码", .en: "Also available directly from the iOS Share Sheet"],
        "pick_photo": [.zh: "从相册选取图片", .en: "Choose from Photos"],
        "paste": [.zh: "粘贴剪贴板图片", .en: "Paste from Clipboard"],
        "source_menu": [.zh: "选择图片", .en: "Select Image"],
        "source_latest": [.zh: "载入最新截图", .en: "Load Latest Screenshot"],
        "source_library": [.zh: "从相册选取…", .en: "Choose from Photos…"],
        "source_paste": [.zh: "粘贴剪贴板图片", .en: "Paste from Clipboard"],
        "status_loading": [.zh: "正在载入图片…", .en: "Loading image…"],
        "status_recognizing": [.zh: "正在识别敏感信息与人脸…", .en: "Recognizing text & faces…"],
        "status_original": [.zh: "正在预览原图 · 松开恢复遮盖", .en: "Peeking original · Release to cover"],
        "status_manual": [.zh: "手动框选：拖拽画框遮罩 · 点手工框删除", .en: "Manual Mode: Drag to cover · Tap manual box to delete"],
        "status_ai_scanning": [.zh: "AI 语义增强扫描中…", .en: "AI semantic scan…"],
        "status_ai_added": [.zh: "AI 补充保护 {n} 处", .en: "AI added {n} items"],
        "status_count": [.zh: "已自动保护 {on} 处隐私 · 长按图片看原图", .en: "{on} items protected · Hold image to peek"],
        "status_count_short": [.zh: "已遮 {on} 处", .en: "{on} covered"],
        "status_none_found": [.zh: "未检测到明显隐私项 · 可开启手动框选遮罩", .en: "No obvious privacy items · Tap viewfinder to draw"],
        "no_screenshot": [.zh: "相册里还没有截图，请从相册选一张", .en: "No screenshot in Photos. Choose an image instead."],
        "recognize_failed": [.zh: "识别失败：{msg}", .en: "Recognition failed: {msg}"],
        "clipboard_empty": [.zh: "剪贴板里没有图片", .en: "No image on the clipboard"],
        "nothing_selected": [.zh: "没有选中要遮盖的内容", .en: "Nothing selected to cover"],
        "generate_failed": [.zh: "生成失败：{msg}", .en: "Generation failed: {msg}"],
        "saved": [.zh: "已存储到系统相册", .en: "Saved to Photos"],
        "save_failed": [.zh: "保存失败", .en: "Save failed"],
        "save_failed_ext": [.zh: "未获相册权限：请先在主应用打开一次隐码授权，或直接点「复制」", .en: "Photos access needed: open Redact once in the main app, or tap Copy"],
        "copied": [.zh: "已复制无隐私图片到剪贴板", .en: "Clean image copied to clipboard"],
        "copy_failed": [.zh: "复制失败", .en: "Copy failed"],
        "share_cancelled": [.zh: "已取消分享", .en: "Share cancelled"],
        "checklist": [.zh: "逐项检查", .en: "Review"],
        "check_summary": [.zh: "已遮盖 {on} / {total} 项", .en: "{on} / {total} Covered"],
        "check_sub": [.zh: "人脸识别 + 本地规则校验 + Apple Intelligence", .en: "Face detection + On-device rules + Apple Intelligence"],
        "check_sub_offline": [.zh: "人脸识别 + 本地规则 + 系统离线词法识别", .en: "Face detection + On-device rules + System NLP"],
        "check_hint": [.zh: "点一下图上的遮挡框也能单独开关；开启手动框选可任意拉框。", .en: "Tap any block on the image to toggle it, or use Manual Mode to draw custom boxes."],
        "check_section": [.zh: "识别类别（多项可展开单独开关）", .en: "Detected Categories (tap multi-item rows to expand)"],
        "check_none": [.zh: "当前图片未识别到敏感内容，可开启底部「手动框选」拉框遮罩。", .en: "Nothing detected automatically. Enable Manual Mode below to draw custom masks."],
        "cover_all": [.zh: "全部遮住", .en: "Cover All"],
        "uncover_all": [.zh: "全部取消", .en: "Uncover All"],
        "ai_badge": [.zh: "AI", .en: "AI"],
        "style_label": [.zh: "遮挡样式", .en: "Mask Style"],
        "manual_label": [.zh: "手动框选模式", .en: "Manual Selection Mode"],
        "undo_manual_short": [.zh: "撤销", .en: "Undo"],
        "peek_label": [.zh: "按住对比原图", .en: "Hold to peek original"],
        "copy": [.zh: "复制", .en: "Copy"],
        "export": [.zh: "导出", .en: "Export"],
        "rotate": [.zh: "旋转", .en: "Rotate"],
        "save_short": [.zh: "保存", .en: "Save"],
        "export_title": [.zh: "导出无隐私截图", .en: "Export Clean Image"],
        "export_summary": [.zh: "PNG 无损导出 · 已遮挡 {n} 处区域", .en: "Lossless PNG · {n} regions covered"],
        "export_exif_clean": [.zh: "已自动抹除 GPS 定位与设备 EXIF · 长按预览图可放大", .en: "GPS & EXIF stripped · Hold preview to zoom"],
        "generating": [.zh: "正在烘焙像素…", .en: "Baking pixels…"],
        "risky_hint": [.zh: "马赛克与模糊存在还原风险，重要证件建议改用「纯色」或「彩虹」遮挡。", .en: "Mosaic and blur may be reversible. Use Solid or Rainbow for IDs and critical secrets."],
        "save_photos": [.zh: "存储到相册", .en: "Save to Photos"],
        "share": [.zh: "分享", .en: "Share"],
        "group_sub": [.zh: "已遮 {on}/{total} 处", .en: "{on}/{total} covered"],
        "settings_title": [.zh: "偏好设置", .en: "Settings"],
        "settings_general_section": [.zh: "通用", .en: "General"],
        "settings_language": [.zh: "界面语言", .en: "Language"],
        "lang_system": [.zh: "跟随系统", .en: "Follow System"],
        "lang_zh": [.zh: "简体中文", .en: "简体中文"],
        "lang_en": [.zh: "English", .en: "English"],
        "settings_autoload_section": [.zh: "启动时自动加载", .en: "Auto-Load on Launch"],
        "settings_autoload_footer": [.zh: "仅在直接打开隐码时生效；从系统分享面板传入图片时始终加载分享的图片。", .en: "Applies when opening Redact directly. Images passed via Share Sheet always load immediately."],
        "autoload_none": [.zh: "不自动加载", .en: "Do Not Auto-Load"],
        "autoload_screenshot": [.zh: "自动载入最新截图", .en: "Load Latest Screenshot"],
        "autoload_clipboard": [.zh: "自动读取剪贴板图片", .en: "Read Image from Clipboard"],
        "settings_moderate_section": [.zh: "个人特征与资料（默认自动打码）", .en: "Personal Info & Faces (Auto-Cover)"],
        "settings_low_section": [.zh: "弱敏感与辅助项（按需开启默认打码）", .en: "Low-Sensitivity & Contextual Items"],
        "settings_low_footer": [.zh: "关闭默认打码的类别仍会被识别并在图上标出虚线框，需要时点一下即可遮盖。「AI 疑似补充项」仅控制不太确定的 AI 提示是否自动打码，并非 AI 总开关；支持 Apple Intelligence 的设备会自动启用 AI 辅助识别。身份证、银行卡、手机号、验证码、出生日期与密码始终受保护。", .en: "Turned-off categories are still detected as dashed candidates you can tap anytime. 'AI uncertain hints' only controls auto-cover for lower-confidence AI guesses (Apple Intelligence runs automatically on eligible devices). Phones, IDs, bank cards, OTPs, and passwords stay protected."],
        "settings_reset": [.zh: "恢复默认设置", .en: "Reset to Defaults"],
        "settings_reset_done": [.zh: "已恢复默认设置", .en: "Defaults restored"],
        "handoff_title": [.zh: "请在主应用中继续处理", .en: "Continue in Redact App"],
        "handoff_subtitle": [.zh: "分享面板内存有限，当前大图已无损暂存，点下方按钮直接进入隐码主应用完成打码。", .en: "This image exceeds the Share Sheet memory budget. Your original file is staged—tap below to open it directly in Redact."],
        "handoff_open_app": [.zh: "在隐码中打开原图", .en: "Open in Redact"],
    ]

    static func kindLabel(_ kind: FindingKind, _ lang: Lang) -> String {
        switch kind {
        case .phone: return t("kind_phone", lang)
        case .idCard: return t("kind_idCard", lang)
        case .bankCard: return t("kind_bankCard", lang)
        case .email: return t("kind_email", lang)
        case .url: return t("kind_url", lang)
        case .ip: return t("kind_ip", lang)
        case .code: return t("kind_code", lang)
        case .plate: return t("kind_plate", lang)
        case .otp: return t("kind_otp", lang)
        case .secret: return t("kind_secret", lang)
        case .name: return t("kind_name", lang)
        case .birthDate: return t("kind_birthDate", lang)
        case .address: return t("kind_address", lang)
        case .face: return t("kind_face", lang)
        case .barcode: return t("kind_barcode", lang)
        case .ai: return t("kind_ai", lang)
        case .manual: return t("kind_manual", lang)
        }
    }

    static func kindIcon(_ kind: FindingKind) -> String {
        switch kind {
        case .face: return "person.crop.square.fill"
        case .barcode: return "qrcode"
        case .phone: return "phone.fill"
        case .idCard: return "person.text.rectangle.fill"
        case .bankCard: return "creditcard.fill"
        case .email: return "envelope.fill"
        case .url: return "link"
        case .ip: return "network"
        case .code: return "number"
        case .plate: return "car.fill"
        case .otp: return "lock.fill"
        case .secret: return "key.fill"
        case .name: return "person.fill"
        case .birthDate: return "calendar"
        case .address: return "house.fill"
        case .ai: return "sparkles"
        case .manual: return "plus.viewfinder"
        }
    }
}
