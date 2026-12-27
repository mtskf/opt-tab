import AppKit
import OptTabCore

/// Draws the interface into PNG files with made-up titles. Nothing is shown on screen.
/// The language is forced here only. The appearance is set in the same way as by the app's setting.
@MainActor func renderReviewImages(to directory: String, resources: String) {
    NSApplication.shared.setActivationPolicy(.prohibited)
    var failures = 0
    func check(_ name: String, _ passed: Bool, _ detail: String = "") {
        print("\(passed ? "PASS" : "FAIL") \(name) \(detail)")
        if !passed { failures += 1 }
    }
    func save(_ name: String, _ data: Data?) {
        guard let data else { return check(name, false, "no image") }
        let url = URL(fileURLWithPath: directory).appendingPathComponent("\(name).png")
        do { try data.write(to: url); print(url.path) } catch { check(name, false, "\(error)") }
    }
    func useLanguage(_ code: String) {
        guard let bundle = Bundle(path: "\(resources)/\(code).lproj") else {
            return check("\(code) strings load", false)
        }
        L10n.bundle = bundle
    }
    let modes = [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)]
    /// Sets the mode of this test app, as a system switch would, and lets AppKit apply it.
    func setMode(_ name: NSAppearance.Name?) {
        NSApp.appearance = name.flatMap(NSAppearance.init(named:))
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
    }

    let icon = NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Finder.app")
    let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
    enum Kind { case open, fullScreen, minimised }
    /// The first window is the current one, as in a normal switch.
    func panel(_ app: String, _ windows: [(String, Kind)], selected: Int) -> SwitcherPanel {
        let panel = SwitcherPanel()
        panel.prepare(
            windows: windows.enumerated().map { index, window in
                .init(title: window.0, isMinimised: window.1 == .minimised,
                      isFullScreen: window.1 == .fullScreen, isCurrent: index == 0)
            },
            appName: app, icon: icon, selected: selected, on: screen)
        return panel
    }
    let long = "A long made-up document title that does not fit on one line of the panel - project - Editor"
    let longJapanese = "架空の資料 とても長い日本語のウィンドウ名で一行には収まらないもの - 確認待ちの下書き.md"
    let longChinese = "虚构的资料 一个非常长的中文窗口标题在面板的一行里无法完整显示 - 等待确认的草稿.md"
    typealias Folder = (title: String, place: String?, kind: Kind)
    let samples: [(
        language: String, app: String, windows: [(String, Kind)], spoken: [String], noWindows: String,
        folders: [Folder], spokenFolder: String
    )] = [
        (language: "en", app: "Editor", windows: [
            ("2026 - Budget", .open), ("2025 - Budget", .open), (long, .fullScreen), (long, .minimised),
            ("", .minimised),
        ], spoken: ["Settings", "2026 - Budget, current window", "\(long), full screen", "Untitled window, minimised"],
         noWindows: "No open windows",
         folders: [
            ("Documents", "~/Projects/Garden/", .open), ("Documents", "~/", .open),
            ("Documents", "~/Projects/A long folder name/Another long folder name/2026/Contracts/", .fullScreen),
            ("A folder with quite a long name for a row", "~/Projects/Garden/2026/Contracts/", .minimised),
            (long, "~/Projects/Garden/", .open), ("Searching “Budget”", nil, .open), ("Applications", "/", .open),
         ], spokenFolder: "Documents, in ~/Projects/Garden/, current window"),
        (language: "ja", app: "表計算", windows: [
            ("2026 - 予算案", .open), ("2025 - 予算案", .open), (longJapanese, .fullScreen),
            (longJapanese, .minimised), ("", .minimised),
        ], spoken: ["設定", "2026 - 予算案、現在のウィンドウ", "\(longJapanese)、フルスクリーン",
                    "名称未設定ウィンドウ、最小化中"],
         noWindows: "開いているウィンドウはありません",
         folders: [
            ("書類", "~/Dev/庭の計画/", .open), ("書類", "~/", .open),
            ("書類", "~/Dev/とても長い名前のフォルダ/もうひとつの長い名前のフォルダ/架空の取引先/2026/契約書/", .fullScreen),
            ("一行の半分より長い名前を持つ架空のフォルダ", "~/Dev/庭の計画/2026/契約書/", .minimised),
            (longJapanese, "~/Dev/庭の計画/", .open), ("“予算”を検索中", nil, .open), ("アプリケーション", "/", .open),
         ], spokenFolder: "書類、場所は ~/Dev/庭の計画/、現在のウィンドウ"),
        (language: "zh-Hans", app: "表格", windows: [
            ("2026 - 预算", .open), ("2025 - 预算", .open), (longChinese, .fullScreen),
            (longChinese, .minimised), ("", .minimised),
        ], spoken: ["设置", "2026 - 预算，当前窗口", "\(longChinese)，全屏幕", "未命名窗口，已最小化"],
         noWindows: "没有打开的窗口",
         folders: [
            ("文稿", "~/Dev/花园计划/", .open), ("文稿", "~/", .open),
            ("文稿", "~/Dev/一个名称非常长的文件夹/另一个名称非常长的文件夹/虚构的客户/2026/合同/", .fullScreen),
            ("一个名称超过半行长度的虚构文件夹示例", "~/Dev/花园计划/2026/合同/", .minimised),
            (longChinese, "~/Dev/花园计划/", .open), ("正在搜索“预算”", nil, .open), ("应用程序", "/", .open),
         ], spokenFolder: "文稿，位于~/Dev/花园计划/，当前窗口"),
    ]

    for sample in samples {
        useLanguage(sample.language)
        setMode(nil)
        let open = panel(sample.app, sample.windows, selected: 1)
        check("no appearance is set", NSApp.appearance == nil && open.appearance == nil)
        // A missing translation silently falls back to English, and the images do not show these texts.
        let labels = accessibilityLabels(in: open.contentView)
        check("VoiceOver texts in \(sample.language)", sample.spoken.allSatisfy(labels.contains),
              "\(sample.spoken)")
        // One panel is drawn in both modes, which also checks that it redraws after a switch.
        var openImages: [Data?] = []
        for (name, mode) in modes {
            setMode(mode)
            let openImage = png(of: open.contentView)
            openImages.append(openImage)
            save("panel-5-\(sample.language)-\(name)", openImage)
            let fresh = panel(sample.app, sample.windows, selected: 1)
            let difference = maximumDifference(openImage, png(of: fresh.contentView))
            check("open panel follows the switch to \(name)", difference <= 2, "difference \(difference)")

            save("panel-1-\(sample.language)-\(name)",
                 png(of: panel(sample.app, Array(sample.windows.prefix(1)), selected: 0).contentView))
            let empty = panel(sample.app, [], selected: 0)
            save("panel-0-\(sample.language)-\(name)", png(of: empty.contentView))
            let texts = empty.contentView.map { textViews(in: $0).map(\.view.stringValue) } ?? []
            check("the panel without windows says so in \(sample.language)",
                  texts == [sample.app, sample.noWindows], "\(texts)")
            // Finder windows, with the places that a real switch adds after the panel has opened.
            let folders = panel("Finder", sample.folders.map { ($0.title, $0.kind) }, selected: 1)
            for (index, folder) in sample.folders.enumerated() {
                if let place = folder.place { folders.showFolder(place, at: index) }
            }
            save("panel-finder-\(sample.language)-\(name)", png(of: folders.contentView))
            let spokenFolder = accessibilityLabels(in: folders.contentView)
            check("VoiceOver reads the place of a folder in \(sample.language)",
                  spokenFolder.contains(sample.spokenFolder), sample.spokenFolder)
            let fifteen = (1...15).map { ("\($0) - \(sample.windows[($0 - 1) % 4].0)", $0 % 4 == 0 ? Kind.minimised : .open) }
            for selected in [3, 14] {
                save("panel-15-\(sample.language)-\(name)-row-\(selected + 1)",
                     png(of: panel(sample.app, fifteen, selected: selected).contentView))
            }
        }
        // Private browser windows, from the titles that Chrome gives them.
        let mark = sample.language == "ja" ? "（シークレット モード）" : " (Incognito)"
        let pages = [
            ("Trip to Hobart – Google Docs", ""), ("Search", mark),
            ("Cheap flights from Melbourne to Tokyo in autumn, compared by price", mark), ("News", mark),
            ("Weather", ""),
        ]
        func browser(_ profile: String) -> SwitcherPanel {
            let titles = pages.map { "\($0.0) - Google Chrome\($0.1)" } + ["Mail - Google Chrome\(mark)\(profile)"]
            let panel = SwitcherPanel()
            panel.prepare(
                windows: ShortTitle.list(
                    of: profile.isEmpty ? titles.dropLast() : titles, appName: "Google Chrome",
                    bundleID: "com.google.Chrome"
                ).enumerated().map { index, title in
                    .init(title: title.page, incognito: title.incognito, ending: title.ending,
                          isMinimised: index == 3, isFullScreen: index == 5, isCurrent: index == 0)
                },
                appName: "Google Chrome", icon: icon, selected: 1, on: screen)
            return panel
        }
        for (name, mode) in modes {
            setMode(mode)
            save("panel-incognito-\(sample.language)-\(name)", png(of: browser("").contentView))
            save("panel-incognito-profile-\(sample.language)-\(name)", png(of: browser(" – Anna").contentView))
        }
        let spokenPages = accessibilityLabels(in: browser("").contentView)
        check("VoiceOver reads the mark of a private window in \(sample.language)",
              spokenPages.contains("Search\(mark)"), "Search\(mark)")
        // Long titles that share their start, with and without an ending that must stay whole.
        let endings = SwitcherPanel()
        endings.prepare(
            windows: [(long, " – Anna"), (long, " (Guest)"), (longJapanese, " – 仕事用"), ("Plan", " – 仕事用"),
                      ("計画", " – Work"), (long, "")].enumerated().map { index, title in
                .init(title: title.0, ending: title.1, isMinimised: index == 2, isCurrent: index == 0)
            },
            appName: sample.app, icon: icon, selected: 1, on: screen)
        save("panel-endings-\(sample.language)", png(of: endings.contentView))
        // The comparison with a fresh panel also passes when both use the same fixed colours.
        // Measured share: 0.988 or more normally, 0.961 or less with a fixed text colour.
        let changed = changedShare(openImages[0], openImages[1])
        check("light and dark panels differ", changed >= 0.97, "changed share \(changed)")
    }

    /// A guide that has moved forward `steps` times, and then maybe got access.
    func guide(_ state: GuideState, steps: Int = 0, granted: Bool = false) -> GuideFlow {
        var flow = GuideFlow(opening: state)
        for _ in 0..<steps { flow.goForward() }
        if granted { flow.update(.ready, now: 0) }
        return flow
    }
    let guides: [(name: String, flow: GuideFlow)] = [
        ("not-allowed-1", guide(.needsPermission)),
        ("not-allowed-2", guide(.needsPermission, steps: 1)),
        ("not-allowed-3", guide(.needsPermission, steps: 2)),
        ("just-allowed", guide(.needsPermission, granted: true)),
        ("allowed-1", guide(.ready)), ("allowed-2", guide(.ready, steps: 1)),
        ("app-missing", guide(.needsApp("Finder"))),
        ("all-apps-needed", guide(.needsAllApps("Finder"))), ("refused", guide(.refused("Finder"))),
    ]
    for language in ["ja", "en", "zh-Hans"] {
        useLanguage(language)
        for (name, mode) in modes {
            setMode(mode)
            var slidePositions: Set<[CGFloat]> = []
            for (page, flow) in guides {
                // Only this page depends on the version of macOS.
                for (version, perApp) in [("", true), ("-before-27.3", false)]
                where perApp || flow.page == .permission {
                    let view = PermissionGuide.view(flow: flow, isPerApp: perApp)
                    let window = NSWindow(
                        contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: true)
                    window.isReleasedWhenClosed = false
                    window.contentView = view
                    let file = "guide-\(language)-\(page)-\(name)\(version)"
                    save(file, png(of: view))
                    let problems = layoutProblems(in: view)
                    check("\(file) fits", problems.isEmpty, problems.joined(separator: "; "))
                    if !flow.slides.isEmpty {
                        if let positions = fixedPositions(in: view) {
                            slidePositions.insert(positions)
                        } else {
                            check("\(file) has a headline, a message and a button", false)
                        }
                    }
                    // A missing translation silently falls back to English.
                    if language != "en" {
                        let english = untranslated(in: view)
                        check("\(file) is translated", english.isEmpty, english.joined(separator: "; "))
                    }
                    if flow.page == .permission, perApp {
                        let name = language == "zh-Hans" ? "好" : "OK"
                        let bold = boldParts(in: view)
                        check("\(file) has only the button \(name) in bold", bold == [name], "\(bold)")
                    }
                }
            }
            check("text and button stay in place on the slides in \(language)",
                  slidePositions.count == 1, "\(slidePositions)")
        }
    }

    setMode(.aqua)
    save("app-icon", png(of: NSImageView(image: Glyph.appIcon(side: 256)), size: 256))
    save("menu-bar-icon-8x", png(of: magnified(Glyph.menuBarImage()), size: 144))
    exit(failures == 0 ? 0 : 1)
}

/// The visible texts and buttons, with their frames in `view`.
@MainActor private func textViews(in view: NSView) -> [(view: NSControl, frame: NSRect)] {
    func find(_ parent: NSView) -> [NSControl] {
        parent.subviews.filter { !$0.isHidden }.flatMap { child -> [NSControl] in
            if child is NSTextField || child is NSButton { return [child as! NSControl] }
            return find(child)
        }
    }
    return find(view).map { ($0, $0.convert($0.bounds, to: view)) }
}

/// Texts that are cut off, leave the card or cover each other.
@MainActor private func layoutProblems(in view: NSView) -> [String] {
    view.layoutSubtreeIfNeeded()
    let texts = textViews(in: view)
    func name(_ control: NSControl) -> String {
        (control as? NSButton)?.title ?? String(control.stringValue.prefix(30))
    }
    var problems: [String] = []
    for (index, text) in texts.enumerated() {
        // Measured from the text itself, because a label that cuts its text off reports that it fits.
        let string = (text.view as? NSButton)?.attributedTitle ?? text.view.attributedStringValue
        let needed = string.boundingRect(
            with: NSSize(width: text.frame.width, height: .greatestFiniteMagnitude),
            options: .usesLineFragmentOrigin)
        if needed.width > text.frame.width + 1 || needed.height > text.frame.height + 2 {
            problems.append("cut off: \(name(text.view))")
        }
        if !view.bounds.insetBy(dx: 16, dy: 8).contains(text.frame) {
            problems.append("outside: \(name(text.view))")
        }
        for other in texts[(index + 1)...]
        where text.frame.insetBy(dx: 1, dy: 1).intersects(other.frame.insetBy(dx: 1, dy: 1)) {
            problems.append("\(name(text.view)) covers \(name(other.view))")
        }
    }
    return problems
}

/// The middle of the headline and the main button, and the top of the message, which can have more
/// lines on one slide than on another. Nil if a part is missing.
@MainActor private func fixedPositions(in view: NSView) -> [CGFloat]? {
    let texts = textViews(in: view)
    let frames = PermissionGuide.fixedParts.compactMap { part in
        texts.first { $0.view.identifier == part }?.frame
    }
    guard frames.count == 3 else { return nil }
    return [frames[0].midY, frames[1].maxY, frames[2].midY].map { $0.rounded() }
}

/// The headline, message and main button if they have no Japanese or Chinese characters.
@MainActor private func untranslated(in view: NSView) -> [String] {
    let parts = PermissionGuide.fixedParts
    return textViews(in: view).map(\.view)
        .filter { part in parts.contains { $0 == part.identifier } }
        .map { ($0 as? NSButton)?.title ?? $0.stringValue }
        .filter {
            $0.range(of: "[\\p{Hiragana}\\p{Katakana}\\p{Han}]", options: .regularExpression) == nil
        }
}

/// The bold parts of the texts that are not bold as a whole.
@MainActor private func boldParts(in view: NSView) -> [String] {
    textViews(in: view).compactMap { $0.view as? NSTextField }.flatMap { field -> [String] in
        let text = field.attributedStringValue
        var parts: [String] = []
        text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { font, range, _ in
            guard range.length < text.length, let font = font as? NSFont,
                  font.fontDescriptor.symbolicTraits.contains(.bold) else { return }
            parts.append(text.attributedSubstring(from: range).string)
        }
        return parts
    }
}

@MainActor private func accessibilityLabels(in view: NSView?) -> [String] {
    (view?.subviews ?? []).flatMap {
        [$0.accessibilityLabel()].compactMap { $0 } + accessibilityLabels(in: $0)
    }
}

/// The icon at 2x menu bar resolution, enlarged without smoothing to show the real pixels.
@MainActor private func magnified(_ image: NSImage) -> NSView? {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 36, pixelsHigh: 36, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    guard let bitmap else { return nil }
    bitmap.size = image.size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    image.draw(in: NSRect(origin: .zero, size: image.size))
    NSGraphicsContext.restoreGraphicsState()
    let large = NSImage(size: NSSize(width: 144, height: 144), flipped: false) { rect in
        NSColor.white.setFill()
        rect.fill()
        NSGraphicsContext.current?.imageInterpolation = .none
        return bitmap.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1,
                           respectFlipped: true, hints: nil)
    }
    return NSImageView(image: large)
}

@MainActor private func png(of view: NSView?, size: CGFloat? = nil) -> Data? {
    guard let view else { return nil }
    if let size { view.frame = NSRect(x: 0, y: 0, width: size, height: size) }
    view.layoutSubtreeIfNeeded()
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    return bitmap.representation(using: .png, properties: [:])
}

/// Largest difference of any colour channel (0-255), or 255 if the images cannot be compared.
private func maximumDifference(_ a: Data?, _ b: Data?) -> Int {
    guard let a = a.flatMap(NSBitmapImageRep.init(data:)), let b = b.flatMap(NSBitmapImageRep.init(data:)),
          a.bytesPerRow == b.bytesPerRow, a.pixelsHigh == b.pixelsHigh,
          let left = a.bitmapData, let right = b.bitmapData else { return 255 }
    return (0..<a.bytesPerRow * a.pixelsHigh).reduce(0) { max($0, abs(Int(left[$1]) - Int(right[$1]))) }
}

/// Share of the pixels (0-1) that clearly differ in some channel, or 0 if the images cannot be compared.
/// Unlike the largest difference, it also drops when only a part, such as the text, keeps its colour.
private func changedShare(_ a: Data?, _ b: Data?) -> Double {
    guard let a = a.flatMap(NSBitmapImageRep.init(data:)), let b = b.flatMap(NSBitmapImageRep.init(data:)),
          a.bytesPerRow == b.bytesPerRow, a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh,
          a.bitsPerPixel == 32, b.bitsPerPixel == 32,
          let left = a.bitmapData, let right = b.bitmapData else { return 0 }
    var changed = 0
    for y in 0..<a.pixelsHigh {
        for x in 0..<a.pixelsWide {
            let pixel = y * a.bytesPerRow + x * 4
            if (pixel..<pixel + 4).contains(where: { abs(Int(left[$0]) - Int(right[$0])) >= 64 }) {
                changed += 1
            }
        }
    }
    return Double(changed) / Double(a.pixelsWide * a.pixelsHigh)
}
