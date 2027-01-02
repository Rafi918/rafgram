// RafGram — v3 Settings: glass-like grouped hub, 52pt rows, short
// titles, no row subtitles. Search still matches hidden explanations.
// Only wired features appear as switches; unwired ones stay hidden.

import UIKit

public final class RafGramSettingsViewController: UITableViewController, UISearchResultsUpdating {

    /// Host-injected native add-account flow (beginNewAuth).
    public var addAccountAction: (() -> Void)?

    // MARK: - Row model

    private enum Nav: String {
        case diagnostics, proxies, font, wallpaper, saved, hiddenLocked
        case ghost, vault, appearance, tools, accounts, about
        case keywords, bookmarks, pins, folders, ghostExceptions, fallbackPIN, translate
    }

    private enum Row {
        case feature(RafGramFeature)
        case nav(Nav)
        case language(RafGramSettingsLanguage)
        case wipeVault
        case addAccount

        /// Deep link copied on long press, Novagram-style.
        var settingsLink: String? {
            switch self {
            case .feature(let feature): return "rafgram://settings/\(feature.rawValue)"
            case .nav(let nav): return "rafgram://settings/\(nav.rawValue)"
            case .language, .wipeVault, .addAccount: return nil
            }
        }
    }

    private struct Section {
        let titleAr: String
        let titleEn: String
        var footerAr: String? = nil
        var footerEn: String? = nil
        let rows: [Row]
    }

    /// v3 hub: short titles, no row subtitles. Wired feature switches
    /// live on the matching sub-page so the first screen stays calm.
    private static let sections: [Section] = [
        Section(titleAr: "", titleEn: "", rows: [
            .nav(.proxies), .nav(.diagnostics), .nav(.ghost), .nav(.vault),
            .nav(.appearance), .nav(.tools), .nav(.translate), .nav(.accounts), .nav(.about),
        ]),
        Section(titleAr: "اللغة", titleEn: "Language", rows: [
            .language(.ar), .language(.en),
        ]),
    ].compactMap { section in
        let rows = section.rows.filter { row in
            if case .feature(let feature) = row { return feature.isWiredInSettings }
            return true
        }
        guard !rows.isEmpty else { return nil }
        return Section(titleAr: section.titleAr, titleEn: section.titleEn,
                       footerAr: section.footerAr, footerEn: section.footerEn, rows: rows)
    }

    // MARK: - Language

    private var lang: RafGramSettingsLanguage { RafGramStore.shared.settingsLanguage }
    private func t(_ ar: String, _ en: String) -> String { lang == .ar ? ar : en }

    /// Flip the whole screen: direction, title, search placeholder and
    /// every section/row string follow the saved language.
    private func applyLanguage() {
        let attribute: UISemanticContentAttribute = lang == .ar ? .forceRightToLeft : .forceLeftToRight
        view.semanticContentAttribute = attribute
        tableView.semanticContentAttribute = attribute
        navigationController?.navigationBar.semanticContentAttribute = attribute
        navigationItem.searchController?.searchBar.semanticContentAttribute = attribute
        navigationItem.searchController?.searchBar.placeholder = t("بحث", "Search")
        title = t("راف گرام", "RafGram")
        tableView.separatorInset = lang == .ar
            ? UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 62)
            : UIEdgeInsets(top: 0, left: 62, bottom: 0, right: 16)
        tableView.reloadData()
    }

    // MARK: - Search (both languages, whatever the UI language is)

    private var searchQuery = "" {
        didSet { cachedSearchResults = nil }
    }
    private var cachedSearchResults: [Row]?
    private var isSearching: Bool { !searchQuery.isEmpty }

    private var searchResults: [Row] {
        if let cachedSearchResults { return cachedSearchResults }
        let results = computeSearchResults()
        cachedSearchResults = results
        return results
    }

    private func computeSearchResults() -> [Row] {
        let query = searchQuery.lowercased()
        guard !query.isEmpty else { return [] }
        return Self.sections.flatMap(\.rows).filter { row in
            switch row {
            case .feature(let feature):
                return [feature.titleAr, feature.detailAr, feature.titleEn,
                        feature.detailEn, feature.rawValue]
                    .contains { $0.lowercased().contains(query) }
            case .nav(let nav):
                let text = navText(nav)
                return [text.titleAr, text.detailAr, text.titleEn, text.detailEn]
                    .contains { $0.lowercased().contains(query) }
            case .language:
                return ["لغة", "عربي", "العربية", "إنجليزي", "language", "arabic", "english"]
                    .contains { $0.contains(query) }
            case .addAccount:
                return ["حساب", "إضافة حساب", "حسابات", "account", "add account"]
                    .contains { $0.contains(query) }
            case .wipeVault:
                return false // destructive rows never surface in search
            }
        }
    }

    public func updateSearchResults(for searchController: UISearchController) {
        searchQuery = (searchController.searchBar.text ?? "").trimmingCharacters(in: .whitespaces)
        tableView.reloadData()
    }

    // MARK: - Lifecycle

    public init() {
        super.init(style: .insetGrouped)
        title = "راف گرام"
    }
    public convenience init(addAccountAction: @escaping () -> Void) {
        self.init()
        self.addAccountAction = addAccountAction
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func viewDidLoad() {
        super.viewDidLoad()
        // System grouped colours follow light/dark; accent is palm green.
        view.tintColor = UIColor(red: 0.07, green: 0.42, blue: 0.30, alpha: 1)
        tableView.backgroundColor = .systemGroupedBackground
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        navigationItem.largeTitleDisplayMode = .always
        navigationController?.navigationBar.prefersLargeTitles = true
        // Title + explanation under every row, so rows size themselves.
        tableView.rowHeight = 52
        tableView.estimatedRowHeight = 52
        if #available(iOS 15.0, *) {
            tableView.sectionHeaderTopPadding = 8
        }
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close, target: self, action: #selector(closeSettings))
        tableView.sectionFooterHeight = UITableView.automaticDimension
        tableView.estimatedSectionFooterHeight = 44
        NotificationCenter.default.addObserver(
            self, selector: #selector(languageChanged),
            name: .rafGramSettingsLanguageChanged, object: nil)
        applyLanguage()
    }

    @objc private func languageChanged() { applyLanguage() }

    private var searchInstalled = false
    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Install search only after presentation settles; attaching a
        // UISearchController during the opening transition is a known
        // crash vector in custom navigation containers.
        guard !searchInstalled else { return }
        searchInstalled = true
        let search = UISearchController(searchResultsController: nil)
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = t("بحث", "Search")
        search.searchBar.semanticContentAttribute =
            lang == .ar ? .forceRightToLeft : .forceLeftToRight
        navigationItem.searchController = search
        definesPresentationContext = true
    }

    @objc private func closeSettings() {
        if presentingViewController != nil {
            dismiss(animated: true)
        } else {
            navigationController?.popViewController(animated: true)
        }
    }

    // MARK: - Icons: one coloured tile per row, never per section

    /// Icon tiles are rendered once and reused; rendering a fresh
    /// UIGraphicsImageRenderer bitmap per cell made Settings scroll pay
    /// for identical 30x30 tiles over and over.
    private static var iconCache: [String: UIImage] = [:]

    /// Telegram-style coloured rounded-square icon tile.
    private func icon(_ symbol: String, _ color: UIColor) -> UIImage? {
        let cacheKey = "\(symbol)|\(color.description)"
        if let cached = Self.iconCache[cacheKey] { return cached }
        let size = CGSize(width: 30, height: 30)
        let config = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        guard let glyph = UIImage(systemName: symbol, withConfiguration: config) else { return nil }
        let rendered = UIGraphicsImageRenderer(size: size).image { _ in
            color.setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 8).fill()
            let glyphSize = glyph.size
            glyph.withTintColor(.white, renderingMode: .alwaysOriginal).draw(
                in: CGRect(x: (size.width - glyphSize.width) / 2,
                           y: (size.height - glyphSize.height) / 2,
                           width: glyphSize.width, height: glyphSize.height))
        }
        Self.iconCache[cacheKey] = rendered
        return rendered
    }

    private func featureIcon(_ feature: RafGramFeature) -> UIImage? {
        switch feature {
        case .proxyWatchdog: return icon("antenna.radiowaves.left.and.right", .systemGreen)
        case .ghostRead: return icon("eye.slash.fill", .systemPurple)
        case .ghostTyping: return icon("keyboard.fill", .systemIndigo)
        case .ghostOnline: return icon("wifi.slash", .systemBlue)
        case .ghostStories: return icon("video.slash.fill", .systemPink)
        case .keepDeleted: return icon("clock.arrow.circlepath", .systemOrange)
        case .keepEdited: return icon("pencil.line", .systemTeal)
        case .saveViewOnce: return icon("timer", .systemPink)
        case .saveRestricted: return icon("lock.doc.fill", .systemBrown)
        case .hideSponsored: return icon("speaker.slash.fill", .systemRed)
        case .hideStories: return icon("photo.stack.fill", .systemMint)
        case .hiddenChats: return icon("archivebox.fill", .systemGray)
        case .chatLock: return icon("lock.fill", .systemIndigo)
        case .templates: return icon("doc.on.doc.fill", .systemBlue)
        case .reminders: return icon("bell.fill", .systemOrange)
        case .downloadManager: return icon("arrow.down.circle.fill", .systemGreen)
        case .superSearch: return icon("magnifyingglass", .systemTeal)
        case .translation: return icon("bubble.left.and.bubble.right.fill", .systemPurple)
        case .autoTranslate: return icon("character.bubble.fill", .systemTeal)
        case .unlimitedAccounts: return icon("person.2.fill", .systemCyan)
        case .callConfirmation: return icon("phone.fill", .systemGreen)
        case .outgoingBold: return icon("bold", .systemBrown)
        case .forwardNoSource: return icon("arrowshape.turn.up.right.fill", .systemBlue)
        case .askBeforeSending: return icon("hand.raised.fill", .systemOrange)
        case .disableAutoDownload: return icon("icloud.slash.fill", .systemRed)
        default: return icon("slider.horizontal.3", .systemGray)
        }
    }

    private func rowIcon(_ row: Row) -> UIImage? {
        switch row {
        case .feature(let feature): return featureIcon(feature)
        case .nav(.diagnostics): return icon("waveform.path.ecg", .systemGreen)
        case .nav(.proxies): return icon("network", .systemCyan)
        case .nav(.font): return icon("textformat", .systemBrown)
        case .nav(.wallpaper): return icon("photo.fill", .systemMint)
        case .nav(.saved): return icon("tray.full.fill", .systemOrange)
        case .nav(.hiddenLocked): return icon("lock.shield.fill", .systemIndigo)
        case .nav(.ghost): return icon("eye.slash.fill", .systemPurple)
        case .nav(.vault): return icon("tray.full.fill", .systemOrange)
        case .nav(.appearance): return icon("paintbrush.fill", .systemMint)
        case .nav(.tools): return icon("wrench.and.screwdriver.fill", .systemBlue)
        case .nav(.accounts): return icon("person.2.fill", .systemCyan)
        case .nav(.about): return icon("info.circle.fill", .systemGray)
        case .nav(.translate): return icon("character.bubble.fill", .systemTeal)
        case .nav(.keywords): return icon("text.magnifyingglass", .systemTeal)
        case .nav(.bookmarks): return icon("bookmark.fill", .systemOrange)
        case .nav(.pins): return icon("pin.fill", .systemYellow)
        case .nav(.folders): return icon("folder.fill", .systemBlue)
        case .nav(.ghostExceptions): return icon("person.crop.circle.badge.checkmark", .systemPurple)
        case .nav(.fallbackPIN): return icon("number.circle.fill", .systemIndigo)
        case .language(.ar): return icon("globe", .systemGreen)
        case .language(.en): return icon("globe", .systemBlue)
        case .addAccount: return icon("person.crop.circle.badge.plus", .systemGreen)
        case .wipeVault: return icon("trash.fill", .systemRed)
        }
    }

    // MARK: - Row text

    private func navText(_ nav: Nav) -> (titleAr: String, detailAr: String, titleEn: String, detailEn: String) {
        switch nav {
        case .diagnostics:
            return ("التشخيص", "حالة الاتصال بنظرة واحدة",
                    "Diagnostics", "Connection status at a glance")
        case .proxies:
            return ("البروكسيات", RafGramProxyPool.shared.statusAr,
                    "Proxies", "Your imported proxies")
        case .font:
            let bold = RafGramStore.shared.fontPrefs.alwaysBold
            return ("الخط", bold ? "عريض دائماً" : "الوزن والحجم والخط العربي والتباعد",
                    "Font", bold ? "Always bold" : "Weight, size, Arabic font and spacing")
        case .wallpaper:
            return ("الخلفية", "خلفية المحادثات",
                    "Wallpaper", "Chat background")
        case .saved:
            let count = RafGramStore.shared.entryCount()
            return ("المحفوظ", RafGramArabicPlurals.items(count),
                    "Saved", count == 1 ? "1 item" : "\(count) items")
        case .hiddenLocked:
            return ("المخفية والمقفلة", "محادثاتك المخفية والمقفلة بمكان واحد",
                    "Hidden & locked", "Your hidden and locked chats in one place")
        case .ghost:
            let on = RafGramStore.shared.isOn(.ghostRead) || RafGramStore.shared.isOn(.ghostTyping)
            return ("وضع الشبح", on ? "مفعّل" : "مطفأ", "Ghost mode", on ? "On" : "Off")
        case .vault:
            return ("الحفظ", RafGramArabicPlurals.items(RafGramStore.shared.entryCount()),
                    "Vault", "Saved items")
        case .appearance:
            return ("المظهر", "الخط والخلفية", "Appearance", "Font and wallpaper")
        case .tools:
            return ("الأدوات", "بحث وتنزيل وقوالب", "Tools", "Search, downloads, templates")
        case .accounts:
            return ("الحسابات", "إضافة حساب", "Accounts", "Add account")
        case .about:
            return ("حول", "راف گرام", "About", "RafGram")
        case .keywords:
            return ("فلاتر الكلمات", "", "Keyword filters", "")
        case .bookmarks:
            return ("العلامات", "", "Bookmarks", "")
        case .pins:
            return ("التثبيت", "", "Pins", "")
        case .folders:
            return ("المجلدات", "", "Folders", "")
        case .ghostExceptions:
            return ("الاستثناءات", "", "Exceptions", "")
        case .fallbackPIN:
            return ("رمز احتياطي", "", "Fallback PIN", "")
        case .translate:
            return ("الترجمة", "", "Translation", "")
        }
    }

    private func row(at indexPath: IndexPath) -> Row? {
        if isSearching {
            let results = searchResults
            return results.indices.contains(indexPath.row) ? results[indexPath.row] : nil
        }
        guard Self.sections.indices.contains(indexPath.section) else { return nil }
        let rows = Self.sections[indexPath.section].rows
        return rows.indices.contains(indexPath.row) ? rows[indexPath.row] : nil
    }

    // MARK: - Table

    public override func numberOfSections(in tableView: UITableView) -> Int {
        isSearching ? 1 : Self.sections.count
    }

    public override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        if isSearching { return t("نتائج البحث", "Search results") }
        guard Self.sections.indices.contains(section) else { return nil }
        let item = Self.sections[section]
        return lang == .ar ? item.titleAr : item.titleEn
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        guard !isSearching, Self.sections.indices.contains(section) else { return nil }
        let item = Self.sections[section]
        return lang == .ar ? item.footerAr : item.footerEn
    }

    public override func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        guard let text = self.tableView(tableView, titleForFooterInSection: section) else { return nil }
        let attribute: UISemanticContentAttribute = lang == .ar ? .forceRightToLeft : .forceLeftToRight
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        label.semanticContentAttribute = attribute
        label.textAlignment = lang == .ar ? .right : .left
        let container = UIView()
        container.semanticContentAttribute = attribute
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 6),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -6),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
        ])
        return container
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if isSearching { return max(searchResults.count, 1) }
        guard Self.sections.indices.contains(section) else { return 0 }
        return Self.sections[section].rows.count
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.imageProperties.maximumSize = CGSize(width: 30, height: 30)
        content.textProperties.numberOfLines = 1
        content.secondaryTextProperties.numberOfLines = 1
        content.secondaryText = nil
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.selectionStyle = .default

        guard let row = row(at: indexPath) else {
            // Empty search state (or a stale index): calm, never a crash.
            content.text = t("لا نتائج", "No results")
            content.secondaryText = nil
            cell.contentConfiguration = content
            cell.selectionStyle = .none
            return cell
        }
        content.image = rowIcon(row)

        switch row {
        case .feature(let feature):
            content.text = feature.title(lang)
            content.secondaryText = nil
            let toggle = UISwitch()
            toggle.isOn = RafGramStore.shared.isOn(feature)
            toggle.accessibilityIdentifier = feature.rawValue
            toggle.accessibilityLabel = feature.title(lang)
            toggle.accessibilityHint = feature.detail(lang)
            toggle.accessibilityValue = toggle.isOn ? t("مفعّل", "On") : t("مطفي", "Off")
            toggle.addTarget(self, action: #selector(toggled(_:)), for: .valueChanged)
            cell.accessoryView = toggle
            cell.selectionStyle = .none
        case .nav(let nav):
            let text = navText(nav)
            content.text = lang == .ar ? text.titleAr : text.titleEn
            let value = lang == .ar ? text.detailAr : text.detailEn
            content.secondaryText = nil
            if !value.isEmpty, case .nav(.ghost) = row {
                content.secondaryText = value
            } else if case .nav(.proxies) = row {
                content.secondaryText = RafGramProxyPool.shared.activeId == nil ? t("مباشر", "Direct") : t("متصل", "Connected")
            }
            cell.accessoryType = .disclosureIndicator
        case .language(let choice):
            // Each language names itself; the explanation follows the UI.
            content.text = choice == .ar ? "العربية" : "English"
            content.secondaryText = nil
            cell.accessoryType = choice == lang ? .checkmark : .none
        case .addAccount:
            content.text = t("إضافة حساب", "Add account")
            content.secondaryText = nil
            cell.accessoryType = .disclosureIndicator
        case .wipeVault:
            content.text = t("مسح الحفظ", "Clear vault")
            content.textProperties.color = .systemRed
            content.secondaryText = nil
        }
        cell.contentConfiguration = content
        return cell
    }

    // MARK: - Actions

    @objc private func toggled(_ sender: UISwitch) {
        guard let feature = RafGramFeature(rawValue: sender.accessibilityIdentifier ?? "") else { return }
        if sender.isOn && (feature == .hiddenChats || feature == .chatLock) && !RafGramWave2.canGatePrivateChats {
            sender.isOn = false
            let alert = UIAlertController(
                title: t("يلزم قفل", "A lock is required"),
                message: t("فعّل رمز الجهاز أو عيّن رمزاً احتياطياً قبل إخفاء المحادثات أو قفلها.",
                           "Set a device passcode or a RafGram fallback PIN before hiding or locking chats."),
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: t("حسناً", "OK"), style: .default))
            present(alert, animated: true)
            return
        }
        if sender.isOn && feature.isRisky {
            let alert = UIAlertController(
                title: feature.title(lang),
                message: t("هذه الميزة تخالف شروط واجهة تيليغرام وقد تعرّض وصول التطبيق للإيقاف. تبقى مطفية إلا إذا أكّدت.",
                           "This feature breaks Telegram's interface terms and could get the app's access suspended. It stays off unless you confirm."),
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: t("إلغاء", "Cancel"), style: .cancel) { _ in sender.isOn = false })
            alert.addAction(UIAlertAction(title: t("تفعيل", "Enable"), style: .destructive) { _ in
                RafGramStore.shared.set(feature, on: true)
            })
            present(alert, animated: true)
        } else {
            RafGramStore.shared.set(feature, on: sender.isOn)
        }
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let row = row(at: indexPath) else { return }
        switch row {
        case .feature:
            return
        case .nav(let nav):
            let vc: UIViewController
            switch nav {
            case .diagnostics: vc = RafGramConnectionDiagnosticsViewController()
            case .proxies: vc = RafGramProxyPoolViewController()
            case .font: vc = RafGramFontViewController()
            case .wallpaper: vc = RafGramWallpaperViewController()
            case .saved: vc = RafGramArchiveViewController()
            case .hiddenLocked:
                vc = RafGramWave2PrivacyViewController(
                    accountPeerId: Int64(RafGramStore.shared.accountKey) ?? 0, nameResolver: nil)
            case .ghost:
                vc = RafGramFeatureListViewController(kind: .ghost)
            case .vault:
                vc = RafGramFeatureListViewController(kind: .vault)
            case .appearance:
                vc = RafGramFeatureListViewController(kind: .appearance)
            case .tools:
                vc = RafGramFeatureListViewController(kind: .tools)
            case .accounts:
                vc = RafGramFeatureListViewController(kind: .accounts, addAccountAction: addAccountAction)
            case .about:
                vc = RafGramFeatureListViewController(kind: .about)
            case .translate:
                vc = RafGramTranslateSettingsController()
            case .keywords:
                vc = RafGramKeywordFiltersViewController()
            case .bookmarks:
                vc = RafGramBookmarksViewController()
            case .pins:
                vc = RafGramLocalPinsViewController()
            case .folders:
                vc = RafGramLocalFoldersViewController()
            case .ghostExceptions:
                vc = RafGramGhostExceptionsViewController()
            case .fallbackPIN:
                vc = RafGramFallbackPINViewController()
            }
            navigationController?.pushViewController(vc, animated: true)
        case .language(let choice):
            guard choice != lang else { return }
            // Saving posts the change; applyLanguage also runs directly
            // so the flip is instant even if the observer is not ready.
            RafGramStore.shared.settingsLanguage = choice
            applyLanguage()
        case .addAccount:
            // Native Telegram add-account flow, injected by the host
            // (patch 0003/0012). Dismiss first so auth presents cleanly.
            let action = addAccountAction
            if presentingViewController != nil {
                dismiss(animated: true) { action?() }
            } else {
                navigationController?.popViewController(animated: true)
                action?()
            }
        case .wipeVault:
            let alert = UIAlertController(
                title: t("مسح الحفظ؟", "Clear the vault?"),
                message: t("ينمسح كل المحذوف والمعدّل المحفوظ لهذا الحساب نهائياً.",
                           "All saved deleted and edited messages for this account are deleted for good."),
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: t("إلغاء", "Cancel"), style: .cancel))
            alert.addAction(UIAlertAction(title: t("مسح", "Clear"), style: .destructive) { _ in
                RafGramStore.shared.wipeArchive()
                tableView.reloadData()
            })
            present(alert, animated: true)
        }
    }

    /// Long press a row to copy its settings link, like Novagram:
    /// rafgram://settings/<feature>
    public override func tableView(_ tableView: UITableView,
                                   contextMenuConfigurationForRowAt indexPath: IndexPath,
                                   point: CGPoint) -> UIContextMenuConfiguration? {
        guard let link = row(at: indexPath)?.settingsLink else { return nil }
        let title = t("نسخ رابط الإعدادات", "Copy settings link")
        let copied = t("نُسخ الرابط", "Link copied")
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            UIMenu(children: [
                UIAction(title: title, image: UIImage(systemName: "link")) { _ in
                    UIPasteboard.general.string = link
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    UIAccessibility.post(notification: .announcement, argument: copied)
                },
            ])
        }
    }
}

/// Calm diagnostics: one large status first; technical detail only here,
/// never on the main Settings page.
final class RafGramConnectionDiagnosticsViewController: UITableViewController {
    init() { super.init(style: .insetGrouped); title = "التشخيص" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.semanticContentAttribute = .forceRightToLeft
        tableView.semanticContentAttribute = .forceRightToLeft
        navigationController?.navigationBar.semanticContentAttribute = .forceRightToLeft
        view.tintColor = UIColor(red: 0.07, green: 0.42, blue: 0.30, alpha: 1)
        tableView.backgroundColor = .systemGroupedBackground
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 76
        tableView.sectionHeaderHeight = 36
        tableView.sectionFooterHeight = 28
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["الحالة الآن", "آخر إجراء", "تفاصيل تقنية"].indices.contains(section) ? ["الحالة الآن", "آخر إجراء", "تفاصيل تقنية"][section] : nil
    }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        section == 2 ? "هذه التفاصيل للتشخيص فقط، ولا تحتاجها بالاستعمال اليومي." : nil
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        [1, 1, 4].indices.contains(section) ? [1, 1, 4][section] : 0
    }
    override func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        indexPath.section == 0 ? 132 : 72
    }

    private var activeEntry: RafGramProxyEntry? {
        RafGramProxyPool.shared.entries.first { $0.id == RafGramProxyPool.shared.activeId }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "d") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "d")
        cell.selectionStyle = .none
        cell.accessoryType = .none
        cell.semanticContentAttribute = .forceRightToLeft
        cell.textLabel?.semanticContentAttribute = .forceRightToLeft
        cell.detailTextLabel?.semanticContentAttribute = .forceRightToLeft
        cell.textLabel?.textAlignment = .right
        cell.detailTextLabel?.textAlignment = .right
        cell.textLabel?.numberOfLines = 0
        cell.detailTextLabel?.numberOfLines = 0

        switch (indexPath.section, indexPath.row) {
        case (0, 0):
            if let ms = activeEntry?.ewmaMs {
                cell.textLabel?.text = "متصل"
                cell.detailTextLabel?.text = "\u{2066}\(String(format: "%.0f", ms)) ms\u{2069}"
            } else {
                cell.textLabel?.text = "مباشر"
                cell.detailTextLabel?.text = RafGramProxyPool.shared.statusAr
            }
            cell.textLabel?.font = .systemFont(ofSize: 34, weight: .bold)
            cell.detailTextLabel?.font = .preferredFont(forTextStyle: .body)
            cell.detailTextLabel?.textColor = .secondaryLabel
        case (1, 0):
            cell.textLabel?.font = .preferredFont(forTextStyle: .headline)
            cell.detailTextLabel?.font = .preferredFont(forTextStyle: .body)
            cell.detailTextLabel?.textColor = .secondaryLabel
            if let action = RafGramProxyWatchdog.shared.lastActionAr,
               let at = RafGramProxyWatchdog.shared.lastActionAt {
                cell.textLabel?.text = action
                cell.detailTextLabel?.text = DateFormatter.localizedString(from: at, dateStyle: .none, timeStyle: .medium)
            } else {
                cell.textLabel?.text = "لا إجراء بعد"
                cell.detailTextLabel?.text = "الاتصال لم يعلق على «يتم التحديث»"
            }
        default:
            cell.textLabel?.font = .preferredFont(forTextStyle: .body)
            cell.detailTextLabel?.font = .preferredFont(forTextStyle: .subheadline)
            cell.detailTextLabel?.textColor = .secondaryLabel
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = "فحص الاتصال"
                cell.detailTextLabel?.text = "مصافحة MTProto حقيقية (res_pq)، مو مجرد ping"
            case 1:
                cell.textLabel?.text = "مركز البيانات"
                cell.detailTextLabel?.text = RafGramProxyWatchdog.shared.currentPathLabel?() ?? "يظهر هنا عند توفره من الاتصال الحالي (مثل DC4)"
            case 2:
                cell.textLabel?.text = "البروكسيات المحفوظة"
                cell.detailTextLabel?.text = "\(RafGramProxyPool.shared.entries.count) — الأسرار محفوظة على الجهاز فقط"
            default:
                cell.textLabel?.text = "بصمة البناء"
                cell.detailTextLabel?.text = "SHA-256 منشورة مع كل إصدار للتحقق من الملف"
            }
        }
        return cell
    }
}

final class RafGramArchiveViewController: UITableViewController {
    /// Cached short date+time formatter (main-thread cell path), rebuilt
    /// only if the locale changes under us.
    private static var cachedDateFormatter: (locale: Locale, formatter: DateFormatter)?
    private static func dateFormatter() -> DateFormatter {
        let locale = Locale.current
        if let cached = cachedDateFormatter, cached.locale == locale {
            return cached.formatter
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        cachedDateFormatter = (locale, formatter)
        return formatter
    }

    private var entries: [RafGramStore.ArchiveEntry] = []
    init() { super.init(style: .insetGrouped); title = "المحفوظ" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var authenticated = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if RafGramStore.shared.isOn(.decoyPIN) {
            let alert = UIAlertController(title: "رمز الحفظ", message: nil, preferredStyle: .alert)
            alert.addTextField { $0.isSecureTextEntry = true; $0.keyboardType = .numberPad }
            alert.addAction(UIAlertAction(title: "فتح", style: .default) { [weak self] _ in
                let pin = alert.textFields?.first?.text ?? ""
                if RafGramDecoyVault.unlockIfDecoy(pin, accountKey: RafGramStore.shared.accountKey) {
                    self?.authenticated = true
                    self?.entries = []
                    self?.tableView.reloadData()
                    return
                }
                RafGramDecoyVault.clear()
                RafGramBiometricGate.run(reason: "فتح الحفظ") {
                    self?.authenticated = true
                    self?.reloadEntries()
                }
            })
            alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
            present(alert, animated: true)
            return
        }
        RafGramBiometricGate.run(reason: "فتح الحفظ") { [weak self] in
            self?.authenticated = true
            self?.reloadEntries()
        }
    }

    private func reloadEntries() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let decoded = RafGramStore.shared.entries()
            DispatchQueue.main.async {
                self?.entries = decoded
                self?.tableView.reloadData()
            }
        }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(entries.count, 1)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "e") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "e")
        if !authenticated {
            cell.textLabel?.text = "الحفظ مقفل"
            cell.detailTextLabel?.text = nil
        } else if entries.isEmpty {
            cell.textLabel?.text = "لا شيء محفوظ بعد"
            cell.detailTextLabel?.text = nil
        } else {
            let e = entries[indexPath.row]
            let kind = e.kind == "deleted" ? "محذوفة" : (e.kind == "edited" ? "معدّلة" : (e.kind == "restricted" ? "مقيدة" : "مرة واحدة"))
            cell.textLabel?.text = e.text.isEmpty ? "(وسائط)" : e.text
            cell.textLabel?.numberOfLines = 3
            cell.detailTextLabel?.text = kind + " · " + Self.dateFormatter().string(from: e.capturedAt)
            if let from = e.editedFromText, !from.isEmpty {
                cell.detailTextLabel?.text = "قبل: \(from)"
            }
        }
        cell.selectionStyle = entries.isEmpty ? .none : .default
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard authenticated, !entries.isEmpty else { return }
        let e = entries[indexPath.row]
        RafGramBiometricGate.run(reason: "تصدير من الحفظ") { [weak self] in
            self?.shareEntry(e)
        }
    }

    private func shareEntry(_ e: RafGramStore.ArchiveEntry) {
        var items: [Any] = []
        if let name = e.mediaFileName, let data = RafGramStore.shared.openMedia(fileName: name) {
            if let image = UIImage(data: data) { items.append(image) }
            else {
                let url = FileManager.default.temporaryDirectory.appendingPathComponent(name.replacingOccurrences(of: ".vault", with: ""))
                try? data.write(to: url, options: [.atomic, .completeFileProtection])
                items.append(url)
            }
        }
        if !e.text.isEmpty { items.append(e.text) }
        guard !items.isEmpty else { return }
        present(UIActivityViewController(activityItems: items, applicationActivities: nil), animated: true)
    }
}


final class RafGramFontViewController: UITableViewController {
    private var prefs: RafGramFontPrefs { RafGramStore.shared.fontPrefs }
    init() { super.init(style: .insetGrouped); title = "الخط" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func numberOfSections(in tableView: UITableView) -> Int { 2 }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        section == 0 ? "معاينة فورية" : "التحكم"
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == 0 ? 1 : 5
    }

    private func previewFont() -> UIFont {
        let p = prefs
        let size = 17 + CGFloat(p.sizeDelta)
        if !p.arabicFont.isEmpty, let f = UIFont(name: p.arabicFont, size: size) {
            return p.alwaysBold ? (UIFont(name: p.arabicFont + "-Bold", size: size) ?? f) : f
        }
        let weights: [UIFont.Weight] = [.regular, .medium, .semibold, .bold, .heavy]
        let w = p.alwaysBold ? UIFont.Weight.bold : weights[max(0, min(4, p.weight))]
        return UIFont.systemFont(ofSize: size, weight: w)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "f") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "f")
        cell.accessoryView = nil; cell.selectionStyle = .none
        let p = prefs
        if indexPath.section == 0 {
            cell.textLabel?.text = "هذه معاينة خط RafGram — رسالة تجريبية 123"
            cell.textLabel?.font = previewFont()
            cell.textLabel?.numberOfLines = 0
            let style = NSMutableParagraphStyle()
            style.lineSpacing = CGFloat(p.lineSpacing)
            cell.textLabel?.attributedText = NSAttributedString(
                string: "هذه معاينة خط RafGram\nسطر ثانٍ لقياس التباعد بين الأسطر",
                attributes: [.font: previewFont(), .paragraphStyle: style])
            cell.detailTextLabel?.text = nil
            return cell
        }
        switch indexPath.row {
        case 0:
            cell.textLabel?.text = "عريض دائماً"
            cell.detailTextLabel?.text = "عرض النصوص عريضاً على جهازك فقط"
            let t = UISwitch(); t.isOn = p.alwaysBold
            t.addTarget(self, action: #selector(boldChanged(_:)), for: .valueChanged)
            cell.accessoryView = t
        case 1:
            cell.textLabel?.text = "وزن الخط"
            let names = ["عادي", "متوسط", "شبه عريض", "عريض", "ثقيل"]
            cell.detailTextLabel?.text = names[max(0, min(4, p.weight))]
            let st = UIStepper(); st.minimumValue = 0; st.maximumValue = 4; st.value = Double(p.weight)
            st.addTarget(self, action: #selector(weightChanged(_:)), for: .valueChanged)
            cell.accessoryView = st
        case 2:
            cell.textLabel?.text = "حجم النص"
            cell.detailTextLabel?.text = String(format: "%+.0f نقطة", p.sizeDelta)
            let st = UIStepper(); st.minimumValue = -3; st.maximumValue = 6; st.value = p.sizeDelta
            st.addTarget(self, action: #selector(sizeChanged(_:)), for: .valueChanged)
            cell.accessoryView = st
        case 3:
            cell.textLabel?.text = "الخط العربي"
            cell.detailTextLabel?.text = RafGramFontPrefs.arabicFonts.first { $0.name == p.arabicFont }?.titleAr ?? "خط النظام"
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
        default:
            cell.textLabel?.text = "تباعد الأسطر"
            cell.detailTextLabel?.text = String(format: "%.0f نقطة", p.lineSpacing)
            let st = UIStepper(); st.minimumValue = 0; st.maximumValue = 8; st.value = p.lineSpacing
            st.addTarget(self, action: #selector(spacingChanged(_:)), for: .valueChanged)
            cell.accessoryView = st
        }
        return cell
    }

    private func update(_ mutate: (inout RafGramFontPrefs) -> Void) {
        var p = prefs; mutate(&p); RafGramStore.shared.fontPrefs = p
        tableView.reloadData()
    }
    @objc private func boldChanged(_ s: UISwitch) { update { $0.alwaysBold = s.isOn } }
    @objc private func weightChanged(_ s: UIStepper) { update { $0.weight = Int(s.value) } }
    @objc private func sizeChanged(_ s: UIStepper) { update { $0.sizeDelta = s.value } }
    @objc private func spacingChanged(_ s: UIStepper) { update { $0.lineSpacing = s.value } }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.section == 1 && indexPath.row == 3 else { return }
        let sheet = UIAlertController(title: "الخط العربي", message: nil, preferredStyle: .actionSheet)
        for font in RafGramFontPrefs.arabicFonts {
            sheet.addAction(UIAlertAction(title: font.titleAr, style: .default) { _ in
                self.update { $0.arabicFont = font.name }
            })
        }
        sheet.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = tableView.cellForRow(at: indexPath)
        }
        present(sheet, animated: true)
    }
}


/// Proxy pool screen: merge many links at once, ranked list, manual
/// checked pick, explicit Direct. Secrets are never shown.
final class RafGramProxyPoolViewController: UITableViewController {
    init() { super.init(style: .insetGrouped); title = "البروكسيات" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tableView.reloadData()
    }
    override func numberOfSections(in tableView: UITableView) -> Int { 3 }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["الحالة", "استيراد ودمج", "بروكسياتي بالترتيب"][section]
    }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        section == 2 ? "استورد فقط بروكسيات تثق بها؛ صاحب البروكسي يرى عناوين اتصالك. لا بروكسيات عامة مجهولة افتراضياً، والسر يبقى على جهازك فقط. الترتيب حسب فحص الاتصال الحقيقي، والمتعثر يُوقَف مؤقتاً ثم يُعاد فحصه." : nil
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return 2 // status + explicit Direct
        case 1: return 3 // paste many, import clipboard, check all
        default: return max(RafGramProxyPool.shared.entries.count, 1)
        }
    }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "p") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "p")
        cell.accessoryType = .none
        cell.selectionStyle = .default
        let pool = RafGramProxyPool.shared
        switch indexPath.section {
        case 0:
            if indexPath.row == 0 {
                cell.textLabel?.text = pool.statusAr
                cell.detailTextLabel?.text = "فحص حقيقي وتبديل تلقائي عند التعليق، ورجوع للمباشر إذا كان أسرع"
                cell.selectionStyle = .none
            } else {
                cell.textLabel?.text = "مباشر بدون بروكسي"
                cell.detailTextLabel?.text = pool.activeId == nil ? "المسار الحالي" : "ارجع للمباشر الآن"
                if pool.activeId == nil { cell.accessoryType = .checkmark }
            }
        case 1:
            let rows = [
                ("الصق روابط بروكسي", "رابط أو أكثر — تُدمج وتُزال المكررات"),
                ("استيراد من الحافظة", "يدمج كل الروابط المنسوخة دفعة واحدة"),
                ("فحص الكل واختيار الأسرع", "الأسرع المُثبت بالفحص يشتغل، وإلا المباشر"),
            ]
            cell.textLabel?.text = rows[indexPath.row].0
            cell.detailTextLabel?.text = rows[indexPath.row].1
        default:
            if pool.entries.isEmpty {
                cell.textLabel?.text = "لا بروكسيات بعد"
                cell.detailTextLabel?.text = "الصق روابط بروكسي تثق بها"
                cell.selectionStyle = .none
            } else {
                let e = pool.ranked[indexPath.row]
                cell.textLabel?.text = "\(indexPath.row + 1). \(e.maskedLabel)"
                if e.isCircuitOpen {
                    cell.detailTextLabel?.text = "متوقف مؤقتاً بعد \(e.consecutiveFailures) إخفاقات — يُعاد فحصه لاحقاً"
                } else if let ms = e.ewmaMs {
                    cell.detailTextLabel?.text = String(format: "%.0f مللي ثانية", ms)
                        + (e.consecutiveFailures > 0 ? " · إخفاقات متتالية \(e.consecutiveFailures)" : "")
                } else {
                    cell.detailTextLabel?.text = "لم يُفحص بعد — اضغط للفحص والتشغيل"
                }
                if e.id == pool.activeId { cell.accessoryType = .checkmark }
            }
        }
        return cell
    }
    private func mergeAndReport(_ text: String) {
        let report = RafGramProxyPool.shared.mergeLinks(text)
        tableView.reloadData()
        let alert = UIAlertController(
            title: "دمج البروكسيات",
            message: report.statusAr + (report.accepted > 0 ? "\nنفحص الآن ونختار الأسرع المُثبت." : ""),
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "حسناً", style: .default) { _ in
            if report.accepted > 0 {
                RafGramProxyPool.shared.activateBest()
                self.tableView.reloadData()
            }
        })
        present(alert, animated: true)
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let pool = RafGramProxyPool.shared
        switch indexPath.section {
        case 0:
            if indexPath.row == 1 {
                pool.activateDirect()
                tableView.reloadData()
            }
        case 1:
            switch indexPath.row {
            case 0:
                let alert = UIAlertController(
                    title: "استيراد ودمج بروكسيات",
                    message: "الصق رابطاً أو أكثر (tg://proxy أو t.me/proxy أو socks)، حتى لو بينها كلام. المكرر يُحذف والجديد يُدمج مع الحالي.",
                    preferredStyle: .alert)
                alert.addTextField { $0.placeholder = "روابط البروكسي" }
                alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
                alert.addAction(UIAlertAction(title: "دمج وفحص", style: .default) { _ in
                    self.mergeAndReport(alert.textFields?.first?.text ?? "")
                })
                present(alert, animated: true)
            case 1:
                mergeAndReport(UIPasteboard.general.string ?? "")
            default:
                pool.activateBest()
                tableView.reloadData()
            }
        default:
            guard !pool.entries.isEmpty else { return }
            let entry = pool.ranked[indexPath.row]
            pool.activateChecked(id: entry.id) { [weak self] _ in
                self?.tableView.reloadData()
            }
        }
    }
    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.section == 2,
              indexPath.row < RafGramProxyPool.shared.entries.count else { return }
        let e = RafGramProxyPool.shared.ranked[indexPath.row]
        RafGramProxyPool.shared.remove(id: e.id)
        tableView.reloadData()
    }
}


final class RafGramWallpaperViewController: UITableViewController, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private var prefs: RafGramWallpaperPrefs { RafGramStore.shared.wallpaper() }
    init() { super.init(style: .insetGrouped); title = "الخلفية" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func numberOfSections(in tableView: UITableView) -> Int { 2 }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        section == 0 ? "معاينة فورية" : "التحكم"
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == 0 ? 1 : 4
    }
    override func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        indexPath.section == 0 ? 180 : UITableView.automaticDimension
    }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "w") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "w")
        cell.accessoryView = nil; cell.selectionStyle = .none; cell.backgroundView = nil
        let p = prefs
        if indexPath.section == 0 {
            let iv = UIImageView(image: RafGramStore.shared.wallpaperImage(size: CGSize(width: 400, height: 180)))
            iv.contentMode = .scaleAspectFill; iv.clipsToBounds = true
            cell.backgroundView = iv
            cell.textLabel?.text = "معاينة الخلفية — النص يبقى مقروءاً"
            cell.textLabel?.textColor = .white
            cell.detailTextLabel?.text = nil
            return cell
        }
        switch indexPath.row {
        case 0:
            cell.textLabel?.text = "النوع"
            cell.detailTextLabel?.text = ["none": "بدون", "color": "لون", "gradient": "تدرج", "photo": "صورة"][p.kind] ?? p.kind
            cell.accessoryType = .disclosureIndicator; cell.selectionStyle = .default
        case 1:
            cell.textLabel?.text = "اختيار صورة من الجهاز"
            cell.detailTextLabel?.text = "تُحفظ على جهازك فقط"
            cell.accessoryType = .disclosureIndicator; cell.selectionStyle = .default
        case 2:
            cell.textLabel?.text = "الضبابية"
            cell.detailTextLabel?.text = String(format: "%.0f%%", p.blur * 100)
            let sl = UISlider(); sl.minimumValue = 0; sl.maximumValue = 1; sl.value = Float(p.blur)
            sl.addTarget(self, action: #selector(blurChanged(_:)), for: .valueChanged)
            cell.accessoryView = sl
        case 3:
            cell.textLabel?.text = "التعتيم"
            cell.detailTextLabel?.text = String(format: "%.0f%%", p.dim * 100)
            let sl = UISlider(); sl.minimumValue = 0; sl.maximumValue = 0.8; sl.value = Float(p.dim)
            sl.addTarget(self, action: #selector(dimChanged(_:)), for: .valueChanged)
            cell.accessoryView = sl
        default:
            cell.textLabel?.text = nil
            cell.detailTextLabel?.text = nil
        }
        return cell
    }
    private func update(_ mutate: (inout RafGramWallpaperPrefs) -> Void) {
        var p = prefs; mutate(&p); RafGramStore.shared.setWallpaper(p)
        tableView.reloadData()
    }
    @objc private func blurChanged(_ s: UISlider) { update { $0.blur = Double(s.value) } }
    @objc private func dimChanged(_ s: UISlider) { update { $0.dim = Double(s.value) } }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.section == 1 else { return }
        if indexPath.row == 0 {
            let sheet = UIAlertController(title: "نوع الخلفية", message: nil, preferredStyle: .actionSheet)
            for (kind, title) in [("none", "بدون"), ("color", "لون أخضر نخلي"), ("gradient", "تدرج أخضر وطيني"), ("photo", "صورة")] {
                sheet.addAction(UIAlertAction(title: title, style: .default) { _ in self.update { $0.kind = kind } })
            }
            sheet.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
            if let pop = sheet.popoverPresentationController { pop.sourceView = tableView.cellForRow(at: indexPath) }
            present(sheet, animated: true)
        } else if indexPath.row == 1 {
            let picker = UIImagePickerController()
            picker.sourceType = .photoLibrary
            picker.delegate = self
            present(picker, animated: true)
        }
    }
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        guard let image = info[.originalImage] as? UIImage,
              let name = RafGramStore.shared.saveWallpaperPhoto(image) else { return }
        update { $0.kind = "photo"; $0.photoFileName = name }
    }
}
