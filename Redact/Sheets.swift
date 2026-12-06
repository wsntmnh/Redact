// Sheets.swift — Review, Export, and Settings sheets for the native Redact
// (隐码) app. Spec §13.8–13.10. SwiftUI, iOS 17+, Swift 5.0 (if/else only in
// view builders; no switch inside result builders).
// All user-visible strings come from I18n.t/tf; finding text is never shown
// in full — only maskSnippet (spec §17.1).
import SwiftUI
import UIKit

// MARK: - Review sheet (spec §13.8)

struct ReviewSheet: View {
    @Binding var findings: [Finding]
    var lang: I18n.Lang
    @Binding var expandedKinds: [FindingKind: Bool]
    var onFindingsChanged: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var groups: [(kind: FindingKind, items: [Finding])] {
        var order: [FindingKind] = []
        var map: [FindingKind: [Finding]] = [:]
        for f in findings {
            if map[f.kind] == nil {
                order.append(f.kind)
                map[f.kind] = []
            }
            map[f.kind]?.append(f)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    private var onCount: Int { findings.filter { $0.enabled }.count }
    private var allOn: Bool { !findings.isEmpty && onCount == findings.count }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.title2)
                            .foregroundStyle(.indigo)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(I18n.tf("check_summary", lang, ["on": "\(onCount)", "total": "\(findings.count)"]))
                                .font(.headline)
                            Text(I18n.t("check_sub_offline", lang))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(allOn ? I18n.t("uncover_all", lang) : I18n.t("cover_all", lang)) {
                            let newValue = !allOn
                            for i in findings.indices { findings[i].enabled = newValue }
                            onFindingsChanged()
                            haptic(.medium)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 4)
                }
                if findings.isEmpty {
                    Section {
                        Text(I18n.t("check_none", lang))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section(header: Text(I18n.t("check_section", lang)),
                            footer: Text(I18n.t("check_hint", lang))) {
                        ForEach(groups, id: \.kind) { group in
                            groupRow(group)
                            if expandedKinds[group.kind] == true && group.items.count > 1 {
                                ForEach(group.items) { item in
                                    itemRow(item)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(I18n.t("checklist", lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(I18n.t("done", lang)) { dismiss() }
                }
            }
        }
    }

    private func setKind(_ kind: FindingKind, enabled: Bool) {
        for i in findings.indices where findings[i].kind == kind {
            findings[i].enabled = enabled
        }
        onFindingsChanged()
        haptic(.light)
    }

    private func kindBinding(_ group: (kind: FindingKind, items: [Finding])) -> Binding<Bool> {
        Binding(
            get: { group.items.contains { $0.enabled } },
            set: { newValue in setKind(group.kind, enabled: newValue) }
        )
    }

    private func itemBinding(_ item: Finding) -> Binding<Bool> {
        Binding(
            get: { findings.first(where: { $0.id == item.id })?.enabled ?? item.enabled },
            set: { newValue in
                if let i = findings.firstIndex(where: { $0.id == item.id }) {
                    findings[i].enabled = newValue
                    onFindingsChanged()
                    haptic(.light)
                }
            }
        )
    }

    private func shortText(for item: Finding) -> String {
        let collapsed = maskSnippet(for: item)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if collapsed.count > 26 { return String(collapsed.prefix(26)) + "…" }
        return collapsed
    }

    @ViewBuilder
    private func groupRow(_ group: (kind: FindingKind, items: [Finding])) -> some View {
        let on = group.items.filter { $0.enabled }.count
        let total = group.items.count
        let hasAI = group.items.contains { $0.source == .ai }
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: I18n.kindIcon(group.kind))
                    .frame(width: 28, height: 28)
                    .background(kindTint(group.kind).opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
                    .foregroundStyle(kindTint(group.kind))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(I18n.kindLabel(group.kind, lang))
                        if hasAI {
                            Text(I18n.t("ai_badge", lang))
                                .font(.caption2)
                                .bold()
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.purple.opacity(0.15), in: Capsule())
                                .foregroundStyle(.purple)
                        }
                    }
                    if total > 1 {
                        Text(I18n.tf("group_sub", lang, ["on": "\(on)", "total": "\(total)"]))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else if let item = group.items.first {
                        Text(maskSnippet(for: item))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if total > 1 {
                    Image(systemName: (expandedKinds[group.kind] == true) ? "chevron.up" : "chevron.down")
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if total > 1 {
                    expandedKinds[group.kind] = !(expandedKinds[group.kind] ?? false)
                } else {
                    setKind(group.kind, enabled: on == 0)
                }
                haptic(.light)
            }
            Toggle("", isOn: kindBinding(group))
                .labelsHidden()
                .tint(.green)
        }
    }

    @ViewBuilder
    private func itemRow(_ item: Finding) -> some View {
        HStack(spacing: 12) {
            Text(shortText(for: item))
                .font(.system(.body, design: .monospaced))
                .lineLimit(1)
            Spacer()
            Toggle("", isOn: itemBinding(item))
                .labelsHidden()
                .tint(.green)
        }
        .padding(.leading, 40)
    }
}

// MARK: - Export sheet (spec §13.9)

struct ExportSheet: View {
    var prep: PreparedImage?
    var findings: [Finding]
    var style: MaskStyle
    var solidColor: SolidColor
    @Binding var exportImage: UIImage?
    var lang: I18n.Lang
    var onToast: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showShare = false

    private var enabledCount: Int { findings.filter { $0.enabled }.count }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ZStack {
                    if let img = exportImage {
                        Image(uiImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .cornerRadius(12)
                            .contextMenu {
                                Button(I18n.t("save_photos", lang)) { saveToPhotos() }
                                Button(I18n.t("copy", lang)) { copyImage() }
                                Button(I18n.t("share", lang)) { showShare = true }
                            }
                    } else {
                        VStack(spacing: 12) {
                            ProgressView()
                            Text(I18n.t("generating", lang))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(spacing: 4) {
                    Text(I18n.tf("export_summary", lang, ["n": "\(enabledCount)"]))
                        .font(.subheadline)
                    Text(I18n.t("export_exif_clean", lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if (style == .mosaic || style == .blur), exportImage != nil {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(I18n.t("risky_hint", lang))
                            .font(.footnote)
                    }
                    .padding(12)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                }
                Spacer()
                HStack(spacing: 12) {
                    Button(I18n.t("share", lang)) { showShare = true }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                        .clipShape(Capsule())
                        .disabled(exportImage == nil)
                    Button(I18n.t("save_photos", lang)) { saveToPhotos() }
                        .buttonStyle(.borderedProminent)
                        .tint(.indigo)
                        .frame(maxWidth: .infinity)
                        .clipShape(Capsule())
                        .disabled(exportImage == nil)
                }
            }
            .padding()
            .navigationTitle(I18n.t("export_title", lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(I18n.t("done", lang)) { dismiss() }
                }
            }
            .task {
                try? await Task.sleep(nanoseconds: 70_000_000)
                if exportImage == nil { bake() }
            }
            .sheet(isPresented: $showShare) {
                if let img = exportImage {
                    ActivityView(activityItems: [img]) { completed in
                        showShare = false
                        if completed {
                            // 导出成功后回到主界面（分享完成时系统已关掉分享页，
                            // 这里再关掉导出页）
                            dismiss()
                            haptic(.medium)
                        } else {
                            onToast("share_cancelled")
                        }
                    }
                }
            }
        }
    }

    private func bake() {
        guard let prep = prep else { return }
        let findings = findings
        let style = style
        let color = solidColor
        Task.detached(priority: .userInitiated) {
            let baked = Render.renderMasked(prep: prep, findings: findings, style: style, solidColor: color)
            await MainActor.run { self.exportImage = baked }
        }
    }

    private func saveToPhotos() {
        guard let img = exportImage else { return }
        Task {
            let ok = await Intake.saveToPhotos(img)
            if ok {
                dismiss()
                onToast("saved")
                haptic(.medium)
            } else {
                onToast("save_failed")
            }
        }
    }

    private func copyImage() {
        guard let img = exportImage else { return }
        if Intake.copyToClipboard(img) {
            onToast("copied")
            haptic(.medium)
        } else {
            onToast("copy_failed")
        }
    }
}

// MARK: - Settings sheet (spec §13.10)

struct SettingsSheet: View {
    @Binding var settings: RedactSettings
    @Binding var findings: [Finding]
    var lang: I18n.Lang
    var onToast: (String) -> Void
    var onInvalidate: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(header: Text(I18n.t("settings_general_section", lang))) {
                    HStack(spacing: 12) {
                        Image(systemName: "globe")
                            .frame(width: 28, height: 28)
                            .background(Color.blue.opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
                            .foregroundStyle(.blue)
                        Text(I18n.t("settings_language", lang))
                        Spacer()
                        Menu {
                            ForEach([RedactSettings.Language.system, .zh, .en], id: \.self) { option in
                                Button {
                                    settings.language = option
                                    settings.save()
                                } label: {
                                    HStack {
                                        Text(languageLabel(option))
                                        if settings.language == option {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(languageLabel(settings.language))
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption)
                            }
                            .foregroundStyle(.secondary)
                        }
                    }
                }
                Section(header: Text(I18n.t("settings_autoload_section", lang)),
                        footer: Text(I18n.t("settings_autoload_footer", lang))) {
                    autoloadRow(.none, icon: "hand.raised")
                    autoloadRow(.latestScreenshot, icon: "sparkles.rectangle.stack")
                    autoloadRow(.clipboard, icon: "doc.on.clipboard")
                }
                Section(header: Text(I18n.t("settings_moderate_section", lang))) {
                    autoCoverRow(kind: .face)
                    autoCoverRow(kind: .name)
                    autoCoverRow(kind: .birthDate)
                    autoCoverRow(kind: .address)
                    autoCoverRow(kind: .email)
                    autoCoverRow(kind: .plate)
                }
                Section(header: Text(I18n.t("settings_low_section", lang)),
                        footer: Text(I18n.t("settings_low_footer", lang))) {
                    autoCoverRow(kind: .code)
                    autoCoverRow(kind: .url)
                    autoCoverRow(kind: .ip)
                    aiMediumRow
                }
                Section {
                    Button(role: .destructive) {
                        settings = .defaults
                        settings.save()
                        onInvalidate()
                        onToast("settings_reset_done")
                        haptic(.medium)
                    } label: {
                        Text(I18n.t("settings_reset", lang))
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(I18n.t("settings_title", lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(I18n.t("done", lang)) { dismiss() }
                }
            }
        }
    }

    private func languageLabel(_ option: RedactSettings.Language) -> String {
        switch option {
        case .system: return I18n.t("lang_system", lang)
        case .zh: return I18n.t("lang_zh", lang)
        case .en: return I18n.t("lang_en", lang)
        }
    }

    private func autoloadLabel(_ option: RedactSettings.AutoLoad) -> String {
        switch option {
        case .none: return I18n.t("autoload_none", lang)
        case .latestScreenshot: return I18n.t("autoload_screenshot", lang)
        case .clipboard: return I18n.t("autoload_clipboard", lang)
        }
    }

    @ViewBuilder
    private func autoloadRow(_ option: RedactSettings.AutoLoad, icon: String) -> some View {
        Button {
            settings.autoLoad = option
            settings.save()
            haptic(.light)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                    .frame(width: 28)
                Text(autoloadLabel(option))
                    .foregroundStyle(.primary)
                Spacer()
                if settings.autoLoad == option {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.indigo)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func settingsValue(for kind: FindingKind) -> Bool {
        switch kind {
        case .face: return settings.autoFace
        case .name: return settings.autoName
        case .birthDate: return settings.autoBirthDate
        case .address: return settings.autoAddress
        case .email: return settings.autoEmail
        case .plate: return settings.autoPlate
        case .code: return settings.autoCode
        case .url: return settings.autoUrl
        case .ip: return settings.autoIp
        default: return true
        }
    }

    private func setSettingsValue(_ kind: FindingKind, _ value: Bool) {
        switch kind {
        case .face: settings.autoFace = value
        case .name: settings.autoName = value
        case .birthDate: settings.autoBirthDate = value
        case .address: settings.autoAddress = value
        case .email: settings.autoEmail = value
        case .plate: settings.autoPlate = value
        case .code: settings.autoCode = value
        case .url: settings.autoUrl = value
        case .ip: settings.autoIp = value
        default: break
        }
    }

    private func applyAutoCover(kind: FindingKind) {
        for i in findings.indices where findings[i].kind == kind {
            findings[i].enabled = shouldAutoEnableKind(kind, settings: settings, isMediumAi: findings[i].isMediumAi)
        }
    }

    private func autoCoverBinding(kind: FindingKind) -> Binding<Bool> {
        Binding(
            get: { settingsValue(for: kind) },
            set: { newValue in
                setSettingsValue(kind, newValue)
                settings.save()
                applyAutoCover(kind: kind)
                onInvalidate()
                haptic(.light)
            }
        )
    }

    @ViewBuilder
    private func autoCoverRow(kind: FindingKind) -> some View {
        HStack(spacing: 12) {
            Image(systemName: I18n.kindIcon(kind))
                .frame(width: 28, height: 28)
                .background(kindTint(kind).opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
                .foregroundStyle(kindTint(kind))
            Text(I18n.kindLabel(kind, lang))
            Spacer()
            Toggle("", isOn: autoCoverBinding(kind: kind))
                .labelsHidden()
                .tint(.green)
        }
    }

    private var aiMediumBinding: Binding<Bool> {
        Binding(
            get: { settings.autoAiMedium },
            set: { newValue in
                settings.autoAiMedium = newValue
                settings.save()
                for i in findings.indices where findings[i].source == .ai && findings[i].label.hasSuffix("?") {
                    findings[i].enabled = shouldAutoEnableKind(findings[i].kind, settings: settings, isMediumAi: findings[i].isMediumAi)
                }
                onInvalidate()
                haptic(.light)
            }
        )
    }

    private var aiMediumRow: some View {
        HStack(spacing: 12) {
            Image(systemName: I18n.kindIcon(.ai))
                .frame(width: 28, height: 28)
                .background(kindTint(.ai).opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
                .foregroundStyle(kindTint(.ai))
            Text(I18n.t("kind_ai_medium", lang))
            Spacer()
            Toggle("", isOn: aiMediumBinding)
                .labelsHidden()
                .tint(.green)
        }
    }
}
