// ContentView.swift — main editor screen for the native Redact (隐码) app.
// Spec §13.2–13.7, §13.11–13.12. SwiftUI, iOS 17+, Swift 5.0 (if/else only in
// view builders; no switch inside result builders).
// Coordinate spaces: findings are pixels of the upright image (top-left
// origin); the canvas converts with k = displayedWidthPt / prep.width.
import SwiftUI
import PhotosUI
import UIKit

struct ContentView: View {
    // MARK: - State

    @State private var settings: RedactSettings
    @State private var prep: PreparedImage?
    @State private var findings: [Finding] = []
    @State private var style: MaskStyle
    @State private var colorIndex: Int
    @State private var customColorHex: String
    @State private var customColor: Color
    @State private var busy: String?
    @State private var toast: String?
    @State private var toastGen = 0
    @State private var showCheck = false
    @State private var showExport = false
    @State private var showSettings = false
    @State private var expandedKinds: [FindingKind: Bool] = [:]
    @State private var peeking = false
    @State private var manualMode = false
    @State private var draftBox: CGRect?
    @State private var exportImage: UIImage?
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var peekPressing = false
    @State private var peekPressStart = Date()
    @State private var peekGen = 0
    @Environment(\.colorScheme) private var colorScheme

    init() {
        let s = RedactSettings.load()
        _settings = State(initialValue: s)
        _style = State(initialValue: s.lastStyle)
        _colorIndex = State(initialValue: s.lastColorIndex)
        _customColorHex = State(initialValue: s.lastCustomColor)
        _customColor = State(initialValue: hexToColor(s.lastCustomColor))
    }

    private var lang: I18n.Lang { I18n.resolve(settings.language) }

    private var currentSolid: SolidColor {
        if colorIndex >= 0 && colorIndex < solidPresets.count { return solidPresets[colorIndex] }
        return parseColorToRgb(customColorHex)
    }

    private var enabledCount: Int { Findings.enabledCount(findings) }
    private var manualCount: Int { findings.filter { $0.kind == .manual }.count }

    // MARK: - Body

    var body: some View {
        ZStack {
            if let prep = prep {
                editorView(prep: prep)
            } else {
                emptyStateView
            }
            VStack {
                Spacer()
                if let toast = toast {
                    Text(toast)
                        .font(.footnote)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
                }
            }
            .padding(.bottom, 170)
            .animation(.easeInOut(duration: 0.25), value: toast)
        }
        .task { boot() }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoPickerItem, matching: .images, photoLibrary: .shared())
        .onChange(of: photoPickerItem) { _, item in
            guard let item else { return }
            photoPickerItem = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    runDetection(image)
                }
            }
        }
        .onChange(of: settings) { _, newSettings in
            // Settings changed from the Settings sheet (e.g. reset to defaults):
            // sync the editor's style/color state and invalidate the export cache.
            var changed = false
            if style != newSettings.lastStyle { style = newSettings.lastStyle; changed = true }
            if colorIndex != newSettings.lastColorIndex { colorIndex = newSettings.lastColorIndex; changed = true }
            if customColorHex != newSettings.lastCustomColor {
                customColorHex = newSettings.lastCustomColor
                customColor = hexToColor(newSettings.lastCustomColor)
                changed = true
            }
            if changed { exportImage = nil }
        }
        .sheet(isPresented: $showCheck) {
            ReviewSheet(findings: $findings, lang: lang, expandedKinds: $expandedKinds,
                        onFindingsChanged: { exportImage = nil })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showExport) {
            ExportSheet(prep: prep, findings: findings, style: style, solidColor: currentSolid,
                        exportImage: $exportImage, lang: lang,
                        onToast: { key in showToast(key) })
                .presentationDetents([.height(520), .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(settings: $settings, findings: $findings, lang: lang,
                          onToast: { key in showToast(key) },
                          onInvalidate: { exportImage = nil })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Boot / intake

    private func boot() {
        switch settings.autoLoad {
        case .none:
            break
        case .latestScreenshot:
            busy = I18n.t("status_loading", lang)
            Task {
                if let img = await Intake.latestScreenshot() {
                    runDetection(img)
                } else {
                    busy = nil
                }
            }
        case .clipboard:
            if let img = Intake.fromClipboard() {
                runDetection(img)
            }
        }
    }

    private func loadLatestScreenshot() {
        busy = I18n.t("status_loading", lang)
        Task {
            if let img = await Intake.latestScreenshot() {
                runDetection(img)
            } else {
                busy = nil
                showToast("no_screenshot")
            }
        }
    }

    private func pasteFromClipboard() {
        if let img = Intake.fromClipboard() {
            runDetection(img)
        } else {
            showToast("clipboard_empty")
        }
    }

    // MARK: - Detection pipeline (spec §13.3; runs off the main thread)

    private func runDetection(_ image: UIImage) {
        showCheck = false
        showExport = false
        findings = []
        manualMode = false
        draftBox = nil
        exportImage = nil
        peeking = false
        busy = I18n.t("status_recognizing", lang)
        let settings = settings
        Task.detached(priority: .userInitiated) {
            let prep = OCR.prepare(image)
            Findings.currentPrep = prep
            let lines = OCR.readLines(prep)
            let faces = OCR.detectFaceRects(prep)
            let barcodes = OCR.detectBarcodeRects(prep)
            let ruleFindings = Findings.findingsFromLines(lines, settings: settings)
            let merged = Findings.dedupe(
                Findings.findingsFromFaces(faces, settings: settings)
                    + Findings.findingsFromBarcodes(barcodes, settings: settings)
                    + ruleFindings)
            await MainActor.run {
                self.prep = prep
                self.findings = merged
                self.busy = nil
            }
        }
    }

    // MARK: - Toast / haptics

    private func showToast(_ key: String) {
        showToastText(I18n.t(key, lang))
    }

    private func showToastText(_ text: String) {
        toastGen += 1
        let gen = toastGen
        toast = text
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            await MainActor.run {
                if gen == toastGen { toast = nil }
            }
        }
    }

    private func flashPeek() {
        peekGen += 1
        let gen = peekGen
        peeking = true
        Task {
            try? await Task.sleep(nanoseconds: 950_000_000)
            await MainActor.run {
                if gen == peekGen { peeking = false }
            }
        }
    }

    // MARK: - Copy / bake

    private func bakeExport() {
        guard let prep = prep else { return }
        let findings = findings
        let style = style
        let color = currentSolid
        Task.detached(priority: .userInitiated) {
            let baked = Render.renderMasked(prep: prep, findings: findings, style: style, solidColor: color)
            await MainActor.run { self.exportImage = baked }
        }
    }

    private func doCopy() {
        guard let prep = prep, enabledCount > 0 else {
            showToast("nothing_selected")
            return
        }
        if let cached = exportImage {
            finishCopy(cached)
            return
        }
        let findings = findings
        let style = style
        let color = currentSolid
        Task.detached(priority: .userInitiated) {
            let baked = Render.renderMasked(prep: prep, findings: findings, style: style, solidColor: color)
            await MainActor.run {
                self.exportImage = baked
                self.finishCopy(baked)
            }
        }
    }

    private func finishCopy(_ image: UIImage) {
        if Intake.copyToClipboard(image) {
            showToast("copied")
            haptic(.medium)
        } else {
            showToast("copy_failed")
        }
    }

    // MARK: - Findings mutation

    private func toggleFinding(_ finding: Finding) {
        if manualMode, finding.kind == .manual {
            findings.removeAll { $0.id == finding.id }
            exportImage = nil
            haptic(.light)
            return
        }
        if let i = findings.firstIndex(where: { $0.id == finding.id }) {
            findings[i].enabled.toggle()
            exportImage = nil
            haptic(.light)
        }
    }

    private func undoManual() {
        if let last = findings.lastIndex(where: { $0.kind == .manual }) {
            findings.remove(at: last)
            exportImage = nil
            haptic(.light)
        }
    }

    // MARK: - Empty state (spec §13.4, v1 plain variant)

    private func emptyButtonWidth(_ screenWidth: CGFloat) -> CGFloat {
        min(232, max(188, screenWidth - 112))
    }

    @ViewBuilder
    private var emptyStateView: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                HStack {
                    Button {
                        showSettings = true
                        haptic(.light)
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .frame(width: 34, height: 34)
                            .background(Color(.secondarySystemFill), in: Circle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                Spacer()
                VStack(spacing: 16) {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(Color.indigo)
                        .frame(width: 64, height: 64)
                        .overlay(
                            Image(systemName: "eye.slash.fill")
                                .font(.title)
                                .foregroundStyle(.white)
                        )
                    Text(I18n.t("app_name", lang))
                        .font(.title)
                        .bold()
                    Text(I18n.t("empty_subtitle", lang))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    VStack(spacing: 12) {
                        Button(I18n.t("pick_photo", lang)) { showPhotoPicker = true }
                            .buttonStyle(.borderedProminent)
                            .tint(.indigo)
                            .frame(width: emptyButtonWidth(geo.size.width))
                            .clipShape(Capsule())
                        Button(I18n.t("paste", lang)) { pasteFromClipboard() }
                            .buttonStyle(.bordered)
                            .frame(width: emptyButtonWidth(geo.size.width))
                            .clipShape(Capsule())
                        Button(I18n.t("source_latest", lang)) { loadLatestScreenshot() }
                            .buttonStyle(.bordered)
                            .frame(width: emptyButtonWidth(geo.size.width))
                            .clipShape(Capsule())
                    }
                    .padding(.top, 8)
                }
                Spacer()
                if let busy = busy {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text(busy)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 24)
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(.secondary)
                        Text(I18n.t("empty_share_tip", lang))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 24)
                }
            }
        }
    }

    // MARK: - Editor canvas (spec §13.5)

    @ViewBuilder
    private func editorView(prep: PreparedImage) -> some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let k = min(geo.size.width / CGFloat(prep.width),
                            geo.size.height / CGFloat(prep.height))
                let dispW = CGFloat(prep.width) * k
                let dispH = CGFloat(prep.height) * k
                ZStack(alignment: .topLeading) {
                    Image(uiImage: prep.image)
                        .resizable()
                        .frame(width: dispW, height: dispH)
                    if !peeking {
                        ForEach(findings) { finding in
                            maskOverlay(for: finding, k: k)
                        }
                        if let draft = draftBox {
                            Rectangle()
                                .fill(Color.indigo.opacity(0.24))
                                .overlay(Rectangle().stroke(Color.indigo, style: StrokeStyle(lineWidth: 2, dash: [6, 3])))
                                .frame(width: draft.width, height: draft.height)
                                .offset(x: draft.minX, y: draft.minY)
                        }
                    }
                }
                .frame(width: dispW, height: dispH)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(.separator), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.20), radius: 14, y: 5)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
                .gesture(manualDragGesture(k: k, dispSize: CGSize(width: dispW, height: dispH)))
                .onLongPressGesture(minimumDuration: 0.3, perform: {}, onPressingChanged: { pressing in
                    if !manualMode { peeking = pressing }
                })
            }
            .padding(.horizontal, 6)
            .padding(.top, 10)
            statusStripView
            dockView
        }
    }

    private func manualDragGesture(k: CGFloat, dispSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .local)
            .onChanged { value in
                guard manualMode else { return }
                let start = value.startLocation
                let cur = value.location
                var rect = CGRect(x: min(start.x, cur.x), y: min(start.y, cur.y),
                                  width: abs(cur.x - start.x), height: abs(cur.y - start.y))
                rect = rect.intersection(CGRect(origin: .zero, size: dispSize))
                draftBox = rect
            }
            .onEnded { _ in
                guard manualMode, let draft = draftBox else { return }
                draftBox = nil
                guard draft.width >= 8, draft.height >= 8 else { return }
                let px = PixelRect(x: draft.minX / k, y: draft.minY / k,
                                   width: draft.width / k, height: draft.height / k)
                let ms = Int(Date().timeIntervalSince1970 * 1000)
                let rand = Int.random(in: 0...999)
                let finding = Finding(id: "m-\(ms)-\(rand)", kind: .manual,
                                      label: I18n.t("kind_manual", lang),
                                      text: "\(Int(px.width))×\(Int(px.height)) px",
                                      rect: px, lineIndex: -1, enabled: true, source: .manual)
                findings.append(finding)
                exportImage = nil
                haptic(.light)
            }
    }

    // MARK: - Mask overlays (spec §13.5)

    private func overlayParams(for f: Finding) -> (fill: AnyShapeStyle, strokeColor: Color, lineWidth: CGFloat, dash: [CGFloat]) {
        if !f.enabled {
            let isAI = f.source == .ai
            let fillColor: Color
            if isAI {
                fillColor = colorScheme == .dark
                    ? Color(red: 191 / 255, green: 90 / 255, blue: 242 / 255).opacity(0.16)
                    : Color(red: 175 / 255, green: 82 / 255, blue: 222 / 255).opacity(0.10)
            } else {
                fillColor = colorScheme == .dark
                    ? Color(red: 255 / 255, green: 159 / 255, blue: 10 / 255).opacity(0.16)
                    : Color(red: 255 / 255, green: 149 / 255, blue: 0 / 255).opacity(0.10)
            }
            let strokeColor: Color = isAI
                ? Color(red: 175 / 255, green: 82 / 255, blue: 222 / 255)
                : Color(red: 255 / 255, green: 149 / 255, blue: 0 / 255)
            return (AnyShapeStyle(fillColor), strokeColor, 1.5, [5, 3])
        }
        let fill: AnyShapeStyle
        var strokeColor = Color(.separator)
        var lineWidth: CGFloat = 0.8
        var dash: [CGFloat] = []
        switch style {
        case .mosaic:
            fill = AnyShapeStyle(colorScheme == .dark
                ? Color(red: 68 / 255, green: 70 / 255, blue: 84 / 255).opacity(0.92)
                : Color(red: 92 / 255, green: 94 / 255, blue: 108 / 255).opacity(0.88))
            strokeColor = Color.white.opacity(0.28)
            dash = [3, 2]
        case .solid:
            fill = AnyShapeStyle(currentSolid.color)
        case .blur:
            fill = AnyShapeStyle(Material.regular)
        case .rainbow:
            let colors = Render.rainbowStops.map { stop in
                Color(red: Double(stop.r) / 255, green: Double(stop.g) / 255, blue: Double(stop.b) / 255)
            }
            fill = AnyShapeStyle(LinearGradient(gradient: Gradient(colors: colors),
                                                 startPoint: .leading, endPoint: .trailing))
        }
        if manualMode && f.kind == .manual {
            strokeColor = .teal
            lineWidth = 1.5
            dash = [4, 2]
        }
        return (fill, strokeColor, lineWidth, dash)
    }

    @ViewBuilder
    private func maskOverlay(for finding: Finding, k: CGFloat) -> some View {
        let w = max(6, finding.rect.width * k)
        let h = max(6, finding.rect.height * k)
        let isArea = finding.kind == .face || finding.kind == .manual
        let radius = isArea ? min(10, max(4, min(w, h) * 0.12)) : min(5, max(3, h * 0.22))
        let params = overlayParams(for: finding)
        RoundedRectangle(cornerRadius: radius)
            .fill(params.fill)
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .stroke(params.strokeColor, style: StrokeStyle(lineWidth: params.lineWidth, dash: params.dash))
            )
            .frame(width: w, height: h)
            .offset(x: finding.rect.x * k, y: finding.rect.y * k)
            .onTapGesture { toggleFinding(finding) }
    }

    // MARK: - Status strip (spec §13.6)

    private func statusPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.footnote)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
            .lineLimit(1)
    }

    private var solidLeftText: String {
        if let busy = busy { return busy }
        if findings.isEmpty { return I18n.t("status_none_found", lang) }
        return I18n.tf("status_count_short", lang, ["on": "\(enabledCount)"])
    }

    private var styleBinding: Binding<MaskStyle> {
        Binding(
            get: { style },
            set: { newValue in
                style = newValue
                settings.lastStyle = newValue
                settings.save()
                exportImage = nil
                haptic(.light)
            }
        )
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { customColor },
            set: { newColor in
                customColor = newColor
                colorIndex = -1
                customColorHex = colorToHex(newColor)
                settings.lastColorIndex = -1
                settings.lastCustomColor = customColorHex
                settings.save()
                exportImage = nil
                haptic(.light)
            }
        )
    }

    @ViewBuilder
    private func presetSwatch(_ i: Int) -> some View {
        Button {
            colorIndex = i
            settings.lastColorIndex = i
            settings.save()
            exportImage = nil
            haptic(.light)
        } label: {
            ZStack {
                Circle()
                    .stroke(colorIndex == i ? Color.indigo : Color(.separator), lineWidth: 2)
                    .frame(width: 26, height: 26)
                Circle()
                    .fill(solidPresets[i].color)
                    .frame(width: 19, height: 19)
            }
            .frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var statusStripView: some View {
        HStack(spacing: 8) {
            if peeking {
                statusPill(I18n.t("status_original", lang), color: .orange)
                Spacer()
            } else if manualMode {
                statusPill(I18n.t("status_manual", lang), color: .indigo)
                Spacer()
                if manualCount > 0 {
                    Button(I18n.t("undo_manual_short", lang), action: undoManual)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            } else if style == .solid {
                Text(solidLeftText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                ForEach(0..<solidPresets.count, id: \.self) { i in
                    presetSwatch(i)
                }
                ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                    .labelsHidden()
            } else if let busy = busy {
                ProgressView()
                    .controlSize(.small)
                Text(busy)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else if findings.isEmpty {
                Text(I18n.t("status_none_found", lang))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text(I18n.tf("status_count", lang, ["on": "\(enabledCount)"]))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
    }

    // MARK: - Bottom dock (spec §13.7; non-glass path: bordered styles +
    // ambient gradient + hairline border + shadow)

    private var manualButton: some View {
        Button {
            manualMode.toggle()
            if manualMode { draftBox = nil }
            haptic(.light)
        } label: {
            Image(systemName: "plus.viewfinder")
                .frame(width: 34, height: 32)
                .background(manualMode ? Color.indigo : Color(.secondarySystemFill),
                            in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(manualMode ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private var peekButton: some View {
        Image(systemName: peeking ? "eye.fill" : "eye")
            .frame(width: 34, height: 32)
            .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 8))
            .foregroundStyle(peeking ? .indigo : .primary)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !peekPressing {
                            peekPressing = true
                            peekPressStart = Date()
                            peekGen += 1
                            peeking = true
                        }
                    }
                    .onEnded { _ in
                        peekPressing = false
                        let dt = Date().timeIntervalSince(peekPressStart)
                        if dt < 0.25 {
                            flashPeek()
                        } else {
                            peeking = false
                        }
                    }
            )
    }

    private var rotateButton: some View {
        Button {
            rotateImage()
        } label: {
            Image(systemName: "rotate.right")
                .frame(width: 34, height: 32)
                .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(I18n.t("rotate", lang))
    }

    // MARK: - Rotate (90° clockwise): rotate the image and transform every
    // finding rect so toggles and manual boxes survive the rotation.
    // (x, y, w, h) in a W×H image -> (H - y - h, x, h, w) in the H×W image.

    private func rotateImage() {
        guard let prep = prep else { return }
        let oldW = CGFloat(prep.width)
        let oldH = CGFloat(prep.height)
        let rotated = OCR.rotate90Clockwise(prep.image)
        let newPrep = OCR.prepare(rotated)
        Findings.currentPrep = newPrep
        let rotatedFindings = findings.map { f -> Finding in
            var nf = f
            let r = f.rect
            nf.rect = PixelRect(x: oldH - r.y - r.height, y: r.x, width: r.height, height: r.width)
            return nf
        }
        self.prep = newPrep
        self.findings = rotatedFindings
        exportImage = nil
        draftBox = nil
        haptic(.light)
    }

    private var settingsCircleButton: some View {
        Button {
            showSettings = true
            haptic(.light)
        } label: {
            Image(systemName: "gearshape.fill")
                .frame(width: 34, height: 34)
                .background(Color(.secondarySystemFill), in: Circle())
        }
        .buttonStyle(.plain)
    }

    private var sourceMenu: some View {
        Menu {
            Button(I18n.t("source_library", lang)) { showPhotoPicker = true }
            Button(I18n.t("source_paste", lang)) { pasteFromClipboard() }
            Button(I18n.t("source_latest", lang)) { loadLatestScreenshot() }
        } label: {
            Image(systemName: "photo.badge.plus")
                .frame(width: 34, height: 34)
                .background(Color(.secondarySystemFill), in: Circle())
        }
        .buttonStyle(.plain)
    }

    private var reviewCircleButton: some View {
        Button {
            showCheck = true
            haptic(.light)
        } label: {
            Image(systemName: "list.bullet.rectangle")
                .frame(width: 34, height: 34)
                .background(Color(.secondarySystemFill), in: Circle())
                .foregroundStyle(findings.isEmpty ? Color.primary : Color.indigo)
        }
        .buttonStyle(.plain)
    }

    private var dockView: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Picker("", selection: styleBinding) {
                    ForEach(MaskStyle.allCases, id: \.self) { s in
                        Text(styleLabel(s, lang)).tag(s)
                    }
                }
                .pickerStyle(.segmented)
                manualButton
                peekButton
                rotateButton
            }
            HStack(spacing: 8) {
                settingsCircleButton
                sourceMenu
                reviewCircleButton
                Button(I18n.t("copy", lang), action: doCopy)
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                    .clipShape(Capsule())
                    .disabled(prep == nil || enabledCount == 0)
                Button(I18n.t("export", lang)) { showExport = true }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                    .clipShape(Capsule())
            }
        }
        .padding(12)
        .background(ambientGradient(scheme: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28).stroke(ambientBorderTint(scheme: colorScheme), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.14), radius: 14, y: 4)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }
}
