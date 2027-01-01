// RafGram — one elegant Arabic Settings section, native look.
// Every feature is an independent switch; risky ones warn before enabling.

import UIKit

public final class RafGramSettingsViewController: UITableViewController, UISearchResultsUpdating {
    private var searchQuery = ""
    private var filteredFeatures: [RafGramFeature] {
        let all = sections.flatMap(\.features)
        guard !searchQuery.isEmpty else { return all }
        return all.filter { $0.titleAr.contains(searchQuery) || $0.detailAr.contains(searchQuery) }
    }
    private var isSearching: Bool { !searchQuery.isEmpty }
    public func updateSearchResults(for searchController: UISearchController) {
        searchQuery = (searchController.searchBar.text ?? "").trimmingCharacters(in: .whitespaces)
        tableView.reloadData()
    }
    private let sections: [(title: String, features: [RafGramFeature])] = RafGramSettingsViewController.rawSections.map { ($0.title, $0.features.filter(\.isWiredInSettings)) }
    private static let rawSections: [(title: String, features: [RafGramFeature])] = [
        ("البروكسي", [.proxyWatchdog]),
        ("وضع الشبح", [.ghostRead, .ghostTyping, .ghostOnline, .ghostStories]),
        ("الخزنة", [.keepDeleted, .keepEdited]),
        ("الحفظ", [.saveViewOnce, .saveRestricted, .hideSponsored, .hideStories]),
        ("الخصوصية", [.hiddenChats, .hiddenChatsLongPress, .chatLock, .unlimitedAccounts, .allAccounts, .foreignNumbers, .disableAutoDownload]),
        ("الأدوات", [.templates, .reminders, .unreadReminder, .downloadManager, .superSearch, .translation, .translateEntireChats, .autoTranslate, .translateButton, .askTranslateOnSend, .voiceToText, .translateVoiceMessages, .shareSettingsLink, .searchSettings]),
        ("التحكم", [.keywordFilters, .streamerMode, .decoyPIN, .chatCategories, .bookmarks, .forwardNoSource, .exportRedaction, .callConfirmation, .unlimitedPins, .unlimitedFolders, .pinsFoldersSync, .channelHistoryButton, .autoAcceptRequests, .saveStoriesHD, .accentColor, .carPlay, .askBeforeSending, .textStyle, .autoTextSuffix, .newAlphabet, .autoSticker, .heartEffect, .viewOnceByDefault, .quickMenuChatList, .callRecording, .voiceChanger, .saveToFiles, .storiesPanel, .mutualContactBadge, .jumpToFirstMessage, .ghostModeButton, .cameraPicker, .roundVideoBackCamera, .roundVideoFromGallery]),
        ("المظهر", []),
        ("البروكسيات", []),
        ("الخلفية", []),
    ]

    public init() {
        super.init(style: .insetGrouped)
        title = "راف گرام"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func viewDidLoad() {
        super.viewDidLoad()
        // Arabic-first even on an English-locale iPhone; system grouped
        // colours follow light/dark, accent is RafGram palm green.
        view.semanticContentAttribute = .forceRightToLeft
        tableView.semanticContentAttribute = .forceRightToLeft
        navigationController?.navigationBar.semanticContentAttribute = .forceRightToLeft
        view.tintColor = UIColor(red: 0.07, green: 0.42, blue: 0.30, alpha: 1)
        tableView.backgroundColor = .systemGroupedBackground
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "feature")
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "action")
        navigationItem.largeTitleDisplayMode = .always
        navigationController?.navigationBar.prefersLargeTitles = true
        tableView.rowHeight = 52
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 62)
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close, target: self, action: #selector(closeSettings))
        tableView.sectionFooterHeight = UITableView.automaticDimension
        tableView.estimatedSectionFooterHeight = 44
    }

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
        search.searchBar.placeholder = "بحث"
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

    /// Telegram-style coloured rounded-square icon tile.
    private func icon(_ symbol: String, _ color: UIColor) -> UIImage? {
        let size = CGSize(width: 30, height: 30)
        let config = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        guard let glyph = UIImage(systemName: symbol, withConfiguration: config) else { return nil }
        return UIGraphicsImageRenderer(size: size).image { _ in
            color.setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 8).fill()
            let glyphSize = glyph.size
            glyph.withTintColor(.white, renderingMode: .alwaysOriginal).draw(
                in: CGRect(x: (size.width - glyphSize.width) / 2,
                           y: (size.height - glyphSize.height) / 2,
                           width: glyphSize.width, height: glyphSize.height))
        }
    }

    private func sectionIcon(_ section: Int) -> UIImage? {
        switch section {
        case 0: return icon("antenna.radiowaves.left.and.right", .systemGreen)
        case 1: return icon("eye.slash.fill", .systemPurple)
        case 2: return icon("clock.arrow.circlepath", .systemOrange)
        case 3: return icon("tray.and.arrow.down.fill", .systemBlue)
        case 4: return icon("lock.shield.fill", .systemIndigo)
        case 5: return icon("wrench.and.screwdriver.fill", .systemTeal)
        case 6: return icon("slider.horizontal.3", .systemPink)
        case 7: return icon("textformat", .systemBrown)
        case 8: return icon("network", .systemCyan)
        case 9: return icon("photo.fill", .systemMint)
        default: return icon("lock.doc.fill", .systemGray)
        }
    }

    public override func numberOfSections(in tableView: UITableView) -> Int { isSearching ? 1 : sections.count + 1 }

    public override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        if isSearching { return "نتائج البحث" }
        return section < sections.count ? sections[section].title : "الخزنة"
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 1: return "مطفأ افتراضياً ويخالف شروط تيليغرام. جرّبه بحساب ثانوي أولاً."
        case sections.count: return "على جهازك فقط. المحادثات السرية لا تُحفظ."
        default: return nil
        }
    }

    public override func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        guard let text = self.tableView(tableView, titleForFooterInSection: section) else { return nil }
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        label.semanticContentAttribute = .forceRightToLeft
        label.textAlignment = .right
        let container = UIView()
        container.semanticContentAttribute = .forceRightToLeft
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
        if isSearching { return max(filteredFeatures.count, 1) }
        guard section < sections.count else { return 3 }
        if section == 0 { return sections[section].features.count + 1 }
        return sections[section].features.isEmpty ? 1 : sections[section].features.count
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if isSearching {
            let cell = tableView.dequeueReusableCell(withIdentifier: "feature", for: indexPath)
            var content = cell.defaultContentConfiguration()
            if filteredFeatures.isEmpty {
                content.text = "لا نتائج"
                content.secondaryText = "جرّب كلمة ثانية"
                cell.accessoryView = nil
            } else {
                guard filteredFeatures.indices.contains(indexPath.row) else { cell.contentConfiguration = content; return cell }
                let feature = filteredFeatures[indexPath.row]
                content.text = feature.titleAr
                let toggle = UISwitch()
                toggle.isOn = RafGramStore.shared.isOn(feature)
                toggle.accessibilityIdentifier = feature.rawValue
            toggle.accessibilityLabel = feature.titleAr
            toggle.accessibilityHint = feature.detailAr
            toggle.accessibilityValue = toggle.isOn ? "مفعّل" : "مطفي"
                toggle.accessibilityLabel = feature.titleAr
                toggle.accessibilityHint = feature.detailAr
                toggle.accessibilityValue = toggle.isOn ? "مفعّل" : "مطفي"
                toggle.addTarget(self, action: #selector(toggled(_:)), for: .valueChanged)
                cell.accessoryView = toggle
            }
            cell.contentConfiguration = content
            cell.selectionStyle = .none
            return cell
        }
        if indexPath.section == 0 && indexPath.row == sections[0].features.count {
            let cell = tableView.dequeueReusableCell(withIdentifier: "action", for: indexPath)
            var content = cell.defaultContentConfiguration()
            content.image = icon("waveform.path.ecg", .systemGreen)
            content.text = "التشخيص"
            cell.contentConfiguration = content
            cell.accessoryView = nil
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
            return cell
        }
        if indexPath.section < sections.count && sections[indexPath.section].features.isEmpty {
            let cell = tableView.dequeueReusableCell(withIdentifier: "action", for: indexPath)
            var content = cell.defaultContentConfiguration()
            content.image = sectionIcon(indexPath.section)
            switch sections[indexPath.section].title {
            case "المظهر":
                let prefs = RafGramStore.shared.fontPrefs
                content.text = "الخط"
                content.secondaryText = prefs.alwaysBold ? "عريض دائماً" : "الوزن والحجم والخط العربي والتباعد"
            case "البروكسيات":
                content.text = "البروكسيات"
                content.secondaryText = RafGramProxyPool.shared.statusAr
            default:
                content.text = "الخلفية"
                content.secondaryText = nil
            }
            cell.contentConfiguration = content
            cell.accessoryType = .disclosureIndicator
            return cell
        }
        if indexPath.section < sections.count {
            guard sections[indexPath.section].features.indices.contains(indexPath.row) else { return tableView.dequeueReusableCell(withIdentifier: "action", for: indexPath) }
            let feature = sections[indexPath.section].features[indexPath.row]
            let cell = tableView.dequeueReusableCell(withIdentifier: "feature", for: indexPath)
            var content = cell.defaultContentConfiguration()
            content.image = sectionIcon(indexPath.section)
            content.text = feature.titleAr
            cell.contentConfiguration = content
            let toggle = UISwitch()
            toggle.isOn = RafGramStore.shared.isOn(feature)
            toggle.accessibilityIdentifier = feature.rawValue
            toggle.accessibilityLabel = feature.titleAr
            toggle.accessibilityHint = feature.detailAr
            toggle.accessibilityValue = toggle.isOn ? "مفعّل" : "مطفي"
            toggle.addTarget(self, action: #selector(toggled(_:)), for: .valueChanged)
            cell.accessoryView = toggle
            cell.selectionStyle = .none
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: "action", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.image = sectionIcon(sections.count)
        if indexPath.row == 0 {
            content.text = "المخفية والمقفلة"
            cell.accessoryType = .disclosureIndicator
        } else if indexPath.row == 1 {
            content.text = "المحفوظ"
            content.secondaryText = RafGramArabicPlurals.items(RafGramStore.shared.entryCount())
            cell.accessoryType = .disclosureIndicator
        } else {
            content.text = "مسح الخزنة"
            content.textProperties.color = .systemRed
            cell.accessoryType = .none
        }
        cell.contentConfiguration = content
        return cell
    }

    @objc private func toggled(_ sender: UISwitch) {
        guard let feature = RafGramFeature(rawValue: sender.accessibilityIdentifier ?? "") else { return }
        if sender.isOn && feature.isRisky {
            let alert = UIAlertController(
                title: feature.titleAr,
                message: "هذه الميزة تخالف شروط واجهة تيليغرام وقد تعرّض وصول التطبيق للإيقاف. تبقى مطفية إلا إذا أكّدت.",
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel) { _ in sender.isOn = false })
            alert.addAction(UIAlertAction(title: "تفعيل", style: .destructive) { _ in
                RafGramStore.shared.set(feature, on: true)
            })
            present(alert, animated: true)
        } else {
            RafGramStore.shared.set(feature, on: sender.isOn)
        }
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 && indexPath.row == sections[0].features.count {
            navigationController?.pushViewController(RafGramConnectionDiagnosticsViewController(), animated: true)
            return
        }
        if indexPath.section < sections.count && sections[indexPath.section].features.isEmpty {
            let vc: UIViewController
            switch sections[indexPath.section].title {
            case "الخط": vc = RafGramFontViewController()
            case "البروكسيات": vc = RafGramProxyPoolViewController()
            default: vc = RafGramWallpaperViewController()
            }
            navigationController?.pushViewController(vc, animated: true)
            return
        }
        guard indexPath.section == sections.count else { return }
        if indexPath.row == 0 {
            navigationController?.pushViewController(
                RafGramWave2PrivacyViewController(accountPeerId: Int64(RafGramStore.shared.accountKey) ?? 0, nameResolver: nil),
                animated: true)
        } else if indexPath.row == 1 {
            navigationController?.pushViewController(RafGramArchiveViewController(), animated: true)
        } else {
            let alert = UIAlertController(title: "مسح الخزنة؟",
                                          message: "ينمسح كل المحذوف والمعدّل المحفوظ لهذا الحساب نهائياً.",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
            alert.addAction(UIAlertAction(title: "مسح", style: .destructive) { _ in
                RafGramStore.shared.wipeArchive()
                tableView.reloadData()
            })
            present(alert, animated: true)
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
    private var entries: [RafGramStore.ArchiveEntry] = []
    init() { super.init(style: .insetGrouped); title = "المحفوظ" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        entries = RafGramStore.shared.entries()
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(entries.count, 1)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "e") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "e")
        if entries.isEmpty {
            cell.textLabel?.text = "لا شيء محفوظ بعد"
            cell.detailTextLabel?.text = "فعّل حفظ المحذوف وستظهر الرسائل هنا"
        } else {
            let e = entries[indexPath.row]
            let kind = e.kind == "deleted" ? "محذوفة" : (e.kind == "edited" ? "معدّلة" : (e.kind == "restricted" ? "مقيدة" : "مرة واحدة"))
            cell.textLabel?.text = e.text.isEmpty ? "(وسائط)" : e.text
            cell.textLabel?.numberOfLines = 3
            cell.detailTextLabel?.text = kind + " · " + DateFormatter.localizedString(from: e.capturedAt, dateStyle: .short, timeStyle: .short)
            if let from = e.editedFromText, !from.isEmpty {
                cell.detailTextLabel?.text = "قبل: \(from)"
            }
        }
        cell.selectionStyle = entries.isEmpty ? .none : .default
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard !entries.isEmpty else { return }
        let e = entries[indexPath.row]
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
            cell.detailTextLabel?.text = "كل النصوص عريضة في المحادثات والواجهة"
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


final class RafGramProxyPoolViewController: UITableViewController {
    init() { super.init(style: .insetGrouped); title = "البروكسيات" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func numberOfSections(in tableView: UITableView) -> Int { 2 }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        section == 0 ? "الحالة" : "بروكسياتي المستوردة"
    }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        section == 1 ? "استورد فقط بروكسيات تثق بها؛ صاحب البروكسي يرى عناوين اتصالك. لا بروكسيات عامة مجهولة افتراضياً، والسر يبقى على جهازك فقط." : nil
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == 0 ? 2 : max(RafGramProxyPool.shared.entries.count, 1)
    }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "p") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "p")
        cell.accessoryType = .none
        if indexPath.section == 0 {
            cell.textLabel?.text = indexPath.row == 0 ? RafGramProxyPool.shared.statusAr : "استيراد رابط بروكسي"
            cell.detailTextLabel?.text = indexPath.row == 0 ? "فحص حقيقي وتبديل تلقائي عند التعليق" : "tg://proxy أو t.me/proxy"
            cell.selectionStyle = indexPath.row == 0 ? .none : .default
        } else if RafGramProxyPool.shared.entries.isEmpty {
            cell.textLabel?.text = "لا بروكسيات بعد"
            cell.detailTextLabel?.text = "الصق رابط بروكسي تثق به"
            cell.selectionStyle = .none
        } else {
            let e = RafGramProxyPool.shared.ranked[indexPath.row]
            cell.textLabel?.text = e.maskedLabel
            cell.detailTextLabel?.text = e.ewmaMs.map { String(format: "%.0f مللي ثانية", $0) } ?? "لم يُفحص بعد"
            if e.id == RafGramProxyPool.shared.activeId { cell.accessoryType = .checkmark }
            cell.selectionStyle = .default
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 && indexPath.row == 1 {
            let alert = UIAlertController(title: "استيراد بروكسي", message: "الصق رابط tg://proxy أو https://t.me/proxy", preferredStyle: .alert)
            alert.addTextField { $0.placeholder = "رابط البروكسي" }
            alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
            alert.addAction(UIAlertAction(title: "استيراد وفحص", style: .default) { _ in
                let text = alert.textFields?.first?.text ?? ""
                if RafGramProxyPool.shared.importLinks(text) > 0 {
                    RafGramProxyPool.shared.activateBest()
                }
                tableView.reloadData()
            })
            present(alert, animated: true)
        } else if indexPath.section == 1 && !RafGramProxyPool.shared.entries.isEmpty {
            RafGramProxyPool.shared.checkAll { tableView.reloadData() }
        }
    }
    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.section == 1 else { return }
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
        section == 0 ? 1 : 5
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
            cell.textLabel?.text = "خلفية لكل محادثة"
            cell.detailTextLabel?.text = "من داخل المحادثة تختار خلفيتها الخاصة"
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
