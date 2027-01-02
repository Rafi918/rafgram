// RafGram — v3 settings sub-pages and local management screens.
// Rows stay short; explanations live in VoiceOver hints only.

import UIKit

final class RafGramFeatureListViewController: UITableViewController {
    enum Kind { case ghost, vault, appearance, tools, accounts, about }

    private let kind: Kind
    private var lang: RafGramSettingsLanguage { RafGramStore.shared.settingsLanguage }
    private func t(_ ar: String, _ en: String) -> String { lang == .ar ? ar : en }

    private var rows: [RafGramSettingsViewController.PageRow] {
        switch kind {
        case .ghost:
            return [
                .feature(.ghostRead), .feature(.ghostSendRead), .feature(.ghostTyping),
                .feature(.ghostOnline), .feature(.ghostStories), .feature(.ghostVoice),
                .navGhostExceptions, .feature(.callConfirmation),
                .feature(.hiddenChats), .feature(.chatLock), .navHidden, .navPIN,
            ]
        case .vault:
            return [
                .feature(.keepDeleted), .feature(.keepEdited),
                .feature(.saveViewOnce), .feature(.saveRestricted),
                .feature(.biometricVault), .navSaved, .wipe,
            ]
        case .appearance:
            return [
                .navFont, .navWallpaper, .feature(.hideStories),
                .feature(.hideSponsored), .feature(.outgoingBold),
            ]
        case .tools:
            return [
                .feature(.superSearch), .feature(.translation), .feature(.autoTranslate),
                .feature(.downloadManager), .feature(.disableAutoDownload),
                .feature(.templates), .feature(.reminders), .feature(.askBeforeSending),
                .feature(.forwardNoSource), .feature(.keywordFilters), .navKeywords,
                .feature(.bookmarks), .navBookmarks, .feature(.unlimitedPins), .navPins,
                .feature(.unlimitedFolders), .navFolders, .feature(.stripExif),
                .feature(.cleanLinks), .feature(.streamerMode),
                .feature(.exportRedaction), .feature(.unreadReminder),
                .feature(.voiceToText), .feature(.chatCategories),
                .feature(.saveToFiles), .feature(.jumpToFirstMessage),
                .feature(.shareSettingsLink), .feature(.translateVoiceMessages),
                .feature(.autoTextSuffix), .navSuffix,
                .feature(.textStyle), .navTextStyle,
                .feature(.newAlphabet), .navPreciseTime,
                .feature(.decoyPIN), .navDecoy,
            ]
        case .accounts:
            return [.navAccounts, .addAccount, .feature(.unlimitedAccounts), .feature(.allAccounts)]
        case .about:
            return [.feature(.proxyWatchdog), .navDiagnostics, .navShare]
        }
    }

    init(kind: Kind) {
        self.kind = kind
        super.init(style: .insetGrouped)
        switch kind {
        case .ghost: title = "وضع الشبح"
        case .vault: title = "الحفظ"
        case .appearance: title = "المظهر"
        case .tools: title = "الأدوات"
        case .accounts: title = "الحسابات"
        case .about: title = "حول"
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 52
        RafGramAccessibility.prepare(self)
        tableView.backgroundColor = .systemGroupedBackground
        let rtl: UISemanticContentAttribute = lang == .ar ? .forceRightToLeft : .forceLeftToRight
        view.semanticContentAttribute = rtl
        tableView.semanticContentAttribute = rtl
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch kind {
        case .ghost: return t("مطفأ افتراضياً. لا يعمل في المحادثات السرية.", "Off by default. Secret chats are excluded.")
        case .vault: return t("المحادثات السرية لا تُحفظ.", "Secret chats are never saved.")
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "p") ?? UITableViewCell(style: .value1, reuseIdentifier: "p")
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.selectionStyle = .default
        cell.textLabel?.textColor = .label
        let row = rows[indexPath.row]
        switch row {
        case .feature(let feature):
            cell.textLabel?.text = feature.title(lang)
            cell.accessibilityHint = feature.detail(lang)
            let toggle = UISwitch()
            toggle.isOn = RafGramStore.shared.isOn(feature)
            toggle.accessibilityIdentifier = feature.rawValue
            toggle.accessibilityLabel = feature.title(lang)
            toggle.accessibilityValue = toggle.isOn ? t("مفعّل", "On") : t("مطفأ", "Off")
            toggle.addTarget(self, action: #selector(toggled(_:)), for: .valueChanged)
            cell.accessoryView = toggle
            cell.selectionStyle = .none
        case .navGhostExceptions:
            cell.textLabel?.text = t("الاستثناءات", "Exceptions")
            let count = RafGramStore.shared.ghostOverridePeerIds(accountPeerId: Int64(RafGramStore.shared.accountKey) ?? 0).count
            cell.detailTextLabel?.text = count == 0 ? t("لا يوجد", "None") : "\(count)"
            cell.accessoryType = .disclosureIndicator
        case .navHidden:
            cell.textLabel?.text = t("المخفية والمقفلة", "Hidden & locked")
            cell.accessoryType = .disclosureIndicator
        case .navPIN:
            cell.textLabel?.text = t("رمز احتياطي", "Fallback PIN")
            cell.accessoryType = .disclosureIndicator
        case .navSaved:
            cell.textLabel?.text = t("المحفوظ", "Saved")
            cell.accessoryType = .disclosureIndicator
        case .navFont:
            cell.textLabel?.text = t("الخط", "Font")
            cell.accessoryType = .disclosureIndicator
        case .navWallpaper:
            cell.textLabel?.text = t("الخلفية", "Wallpaper")
            cell.accessoryType = .disclosureIndicator
        case .navKeywords:
            cell.textLabel?.text = t("كلمات الفلتر", "Filter words")
            cell.accessoryType = .disclosureIndicator
        case .navBookmarks:
            cell.textLabel?.text = t("العلامات", "Bookmarks")
            cell.accessoryType = .disclosureIndicator
        case .navPins:
            cell.textLabel?.text = t("التثبيت المحلي", "Local pins")
            cell.accessoryType = .disclosureIndicator
        case .navFolders:
            cell.textLabel?.text = t("المجلدات المحلية", "Local folders")
            cell.accessoryType = .disclosureIndicator
        case .navDiagnostics:
            cell.textLabel?.text = t("التشخيص", "Diagnostics")
            cell.accessoryType = .disclosureIndicator
        case .navShare:
            cell.textLabel?.text = t("مشاركة الإعدادات", "Share settings")
            cell.accessoryType = .disclosureIndicator
        case .navSuffix:
            cell.textLabel?.text = t("نص اللاحقة", "Suffix text")
            cell.detailTextLabel?.text = RafGramWave3.textSuffix()
            cell.accessoryType = .disclosureIndicator
        case .navTextStyle:
            cell.textLabel?.text = t("شكل النص", "Text look")
            cell.detailTextLabel?.text = RafGramWave3.textStyle().rawValue
            cell.accessoryType = .disclosureIndicator
        case .navPreciseTime:
            cell.textLabel?.text = t("وقت بالثواني", "Time with seconds")
            let toggle = UISwitch()
            toggle.isOn = RafGramWave3.preciseTimeEnabled()
            toggle.accessibilityLabel = t("وقت بالثواني", "Time with seconds")
            toggle.addTarget(self, action: #selector(togglePreciseTime(_:)), for: .valueChanged)
            cell.accessoryView = toggle
            cell.selectionStyle = .none
        case .navDecoy:
            cell.textLabel?.text = t("رمز وهمي", "Decoy PIN")
            cell.accessoryType = .disclosureIndicator
        case .navAccounts:
            cell.textLabel?.text = t("كل الحسابات", "All accounts")
            cell.accessoryType = .disclosureIndicator
        case .addAccount:
            cell.textLabel?.text = t("إضافة حساب", "Add account")
            cell.accessoryType = .disclosureIndicator
        case .wipe:
            cell.textLabel?.text = t("مسح الحفظ", "Clear saved")
            cell.textLabel?.textColor = .systemRed
        }
        return cell
    }

    @objc private func togglePreciseTime(_ sender: UISwitch) {
        RafGramWave3.setPreciseTime(sender.isOn)
    }

    @objc private func toggled(_ sender: UISwitch) {
        guard let feature = RafGramFeature(rawValue: sender.accessibilityIdentifier ?? "") else { return }
        if sender.isOn && (feature == .hiddenChats || feature == .chatLock) && !RafGramWave2.canGatePrivateChats {
            sender.isOn = false
            return
        }
        if sender.isOn && feature.isRisky {
            let alert = UIAlertController(title: feature.title(lang),
                                          message: t("هذه الميزة تخالف شروط تيليغرام. تبقى مطفية إلا إذا أكّدت.",
                                                     "This feature breaks Telegram terms. It stays off unless you confirm."),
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

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch rows[indexPath.row] {
        case .feature, .wipe:
            if case .wipe = rows[indexPath.row] {
                RafGramBiometricGate.run(reason: "مسح الحفظ") {
                    RafGramStore.shared.wipeArchive()
                }
            }
        case .navGhostExceptions:
            navigationController?.pushViewController(RafGramGhostExceptionsViewController(), animated: true)
        case .navHidden:
            navigationController?.pushViewController(RafGramWave2PrivacyViewController(), animated: true)
        case .navPIN:
            navigationController?.pushViewController(RafGramFallbackPINViewController(), animated: true)
        case .navSaved:
            navigationController?.pushViewController(RafGramArchiveViewController(), animated: true)
        case .navFont:
            navigationController?.pushViewController(RafGramFontViewController(), animated: true)
        case .navWallpaper:
            navigationController?.pushViewController(RafGramWallpaperViewController(), animated: true)
        case .navKeywords:
            navigationController?.pushViewController(RafGramKeywordFiltersViewController(), animated: true)
        case .navBookmarks:
            navigationController?.pushViewController(RafGramBookmarksViewController(), animated: true)
        case .navPins:
            navigationController?.pushViewController(RafGramLocalPinsViewController(), animated: true)
        case .navFolders:
            navigationController?.pushViewController(RafGramLocalFoldersViewController(), animated: true)
        case .navDiagnostics:
            navigationController?.pushViewController(RafGramConnectionDiagnosticsViewController(), animated: true)
        case .navSuffix:
            let alert = UIAlertController(title: t("نص اللاحقة", "Suffix text"), message: nil, preferredStyle: .alert)
            alert.addTextField { $0.text = RafGramWave3.textSuffix() }
            alert.addAction(UIAlertAction(title: t("إلغاء", "Cancel"), style: .cancel))
            alert.addAction(UIAlertAction(title: t("حفظ", "Save"), style: .default) { _ in
                RafGramWave3.setTextSuffix(alert.textFields?.first?.text ?? "")
                self.tableView.reloadData()
            })
            present(alert, animated: true)
        case .navTextStyle:
            let sheet = UIAlertController(title: t("شكل النص", "Text look"), message: nil, preferredStyle: .actionSheet)
            for style in [RafGramWave3.TextStyle.plain, .bold, .italic, .mono, .strike] {
                sheet.addAction(UIAlertAction(title: style.rawValue, style: .default) { _ in
                    RafGramWave3.setTextStyle(style)
                    self.tableView.reloadData()
                })
            }
            sheet.addAction(UIAlertAction(title: t("إلغاء", "Cancel"), style: .cancel))
            present(sheet, animated: true)
        case .navPreciseTime:
            break
        case .navShare:
            guard RafGramStore.shared.isOn(.shareSettingsLink) else {
                let alert = UIAlertController(title: t("المشاركة مطفأة", "Sharing is off"), message: t("شغّل «رابط مشاركة الإعدادات» أولاً.", "Turn on Share settings link first."), preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: t("حسناً", "OK"), style: .default))
                present(alert, animated: true)
                return
            }
            let enabled = RafGramFeature.allCases.filter { RafGramStore.shared.isOn($0) && $0.isWiredInSettings && !$0.isRisky }
            let link = RafGramWave3.settingsShareLink(enabled: enabled)
            UIPasteboard.general.string = link
            let alert = UIAlertController(title: t("نُسخ الرابط", "Link copied"), message: t("الرابط يحمل المفاتيح فقط، بلا أسرار.", "The link carries switches only, with no secrets."), preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: t("حسناً", "OK"), style: .default))
            present(alert, animated: true)
        case .navDecoy:
            navigationController?.pushViewController(RafGramDecoyPINViewController(), animated: true)
        case .navAccounts:
            navigationController?.pushViewController(RafGramAccountsViewController(), animated: true)
        case .addAccount:
            RafGramAccountsBridge.beginQRLogin?()
        }
    }
}

extension RafGramSettingsViewController {
    enum PageRow {
        case feature(RafGramFeature)
        case navGhostExceptions, navHidden, navPIN, navSaved, navFont, navWallpaper
        case navKeywords, navBookmarks, navPins, navFolders, navDiagnostics, navDecoy
        case navAccounts, navShare, navSuffix, navTextStyle, navPreciseTime, addAccount, wipe
    }
}

final class RafGramKeywordFiltersViewController: UITableViewController {
    private var rules: [RafGramWave3.KeywordRule] {
        RafGramWave3.keywordRules(accountKey: RafGramStore.shared.accountKey)
    }
    init() { super.init(style: .insetGrouped); title = "فلاتر الكلمات" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addRule))
        RafGramAccessibility.prepare(self)
    }
    @objc private func addRule() {
        let alert = UIAlertController(title: "كلمة جديدة", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "الكلمة" }
        alert.addAction(UIAlertAction(title: "إخفاء", style: .default) { _ in
            self.save(phrase: alert.textFields?.first?.text ?? "", hide: true)
        })
        alert.addAction(UIAlertAction(title: "كتم فقط", style: .default) { _ in
            self.save(phrase: alert.textFields?.first?.text ?? "", hide: false)
        })
        alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        present(alert, animated: true)
    }
    private func save(phrase: String, hide: Bool) {
        let trimmed = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var next = rules
        next.append(.init(phrase: trimmed, hideMessage: hide))
        RafGramWave3.setKeywordRules(next, accountKey: RafGramStore.shared.accountKey)
        tableView.reloadData()
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { max(rules.count, 1) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "k") ?? UITableViewCell(style: .value1, reuseIdentifier: "k")
        if rules.isEmpty {
            cell.textLabel?.text = "لا كلمات بعد"
            cell.selectionStyle = .none
        } else {
            let rule = rules[indexPath.row]
            cell.textLabel?.text = rule.phrase
            cell.detailTextLabel?.text = rule.hideMessage ? "إخفاء" : "كتم"
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.row < rules.count else { return }
        var next = rules
        next.remove(at: indexPath.row)
        RafGramWave3.setKeywordRules(next, accountKey: RafGramStore.shared.accountKey)
        tableView.reloadData()
    }
}

final class RafGramBookmarksViewController: UITableViewController {
    private var items: [RafGramWave3.Bookmark] { RafGramWave3.bookmarks(accountKey: RafGramStore.shared.accountKey) }
    init() { super.init(style: .insetGrouped); title = "العلامات" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() { super.viewDidLoad(); RafGramAccessibility.prepare(self) }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); tableView.reloadData() }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { max(items.count, 1) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "b") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "b")
        if items.isEmpty {
            cell.textLabel?.text = "لا علامات بعد"
            cell.detailTextLabel?.text = nil
        } else {
            cell.textLabel?.text = items[indexPath.row].preview
            cell.detailTextLabel?.text = nil
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.row < items.count else { return }
        _ = RafGramWave3.toggleBookmark(items[indexPath.row], accountKey: RafGramStore.shared.accountKey)
        tableView.reloadData()
    }
}

final class RafGramLocalPinsViewController: UITableViewController {
    private var pins: [RafGramWave3.LocalPin] { RafGramWave3.localPins(accountKey: RafGramStore.shared.accountKey) }
    init() { super.init(style: .insetGrouped); title = "التثبيت" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addPin))
        RafGramAccessibility.prepare(self)
    }
    @objc private func addPin() {
        let alert = UIAlertController(title: "معرّف المحادثة", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.keyboardType = .numberPad; $0.placeholder = "peer id" }
        alert.addAction(UIAlertAction(title: "تثبيت", style: .default) { _ in
            guard let id = Int64(alert.textFields?.first?.text ?? "") else { return }
            _ = RafGramWave3.toggleLocalPin(peerId: id, accountKey: RafGramStore.shared.accountKey)
            self.tableView.reloadData()
        })
        alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        present(alert, animated: true)
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { max(pins.count, 1) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "pin") ?? UITableViewCell(style: .default, reuseIdentifier: "pin")
        cell.textLabel?.text = pins.isEmpty ? "لا تثبيت محلي" : "محادثة \(pins[indexPath.row].peerId)"
        return cell
    }
    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.row < pins.count else { return }
        _ = RafGramWave3.toggleLocalPin(peerId: pins[indexPath.row].peerId, accountKey: RafGramStore.shared.accountKey)
        tableView.reloadData()
    }
}

final class RafGramLocalFoldersViewController: UITableViewController {
    private var folders: [RafGramWave3.LocalFolder] { RafGramWave3.localFolders(accountKey: RafGramStore.shared.accountKey) }
    init() { super.init(style: .insetGrouped); title = "المجلدات" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addFolder))
        RafGramAccessibility.prepare(self)
    }
    @objc private func addFolder() {
        let alert = UIAlertController(title: "مجلد جديد", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "الاسم" }
        alert.addAction(UIAlertAction(title: "إنشاء", style: .default) { _ in
            let name = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { return }
            _ = RafGramWave3.createLocalFolder(name: name, accountKey: RafGramStore.shared.accountKey)
            self.tableView.reloadData()
        })
        alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        present(alert, animated: true)
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { max(folders.count, 1) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "f") ?? UITableViewCell(style: .value1, reuseIdentifier: "f")
        if folders.isEmpty {
            cell.textLabel?.text = "لا مجلدات بعد"
        } else {
            cell.textLabel?.text = folders[indexPath.row].name
            cell.detailTextLabel?.text = "\(folders[indexPath.row].peerIds.count)"
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.row < folders.count else { return }
        RafGramWave3.deleteLocalFolder(id: folders[indexPath.row].id, accountKey: RafGramStore.shared.accountKey)
        tableView.reloadData()
    }
}

final class RafGramGhostExceptionsViewController: UITableViewController {
    private var ids: [Int64] {
        RafGramStore.shared.ghostOverridePeerIds(accountPeerId: Int64(RafGramStore.shared.accountKey) ?? 0)
    }
    init() { super.init(style: .insetGrouped); title = "الاستثناءات" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(add))
        RafGramAccessibility.prepare(self)
    }
    @objc private func add() {
        let alert = UIAlertController(title: "معرّف المحادثة", message: "تشغيل الشبح أو إطفاؤه لهذه المحادثة فقط", preferredStyle: .alert)
        alert.addTextField { $0.keyboardType = .numbersAndPunctuation }
        alert.addAction(UIAlertAction(title: "شبح هنا", style: .default) { _ in self.set(alert, true) })
        alert.addAction(UIAlertAction(title: "بدون شبح", style: .default) { _ in self.set(alert, false) })
        alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        present(alert, animated: true)
    }
    private func set(_ alert: UIAlertController, _ on: Bool) {
        guard let id = Int64(alert.textFields?.first?.text ?? "") else { return }
        RafGramStore.shared.setGhostOverride(on, peerId: id, accountPeerId: Int64(RafGramStore.shared.accountKey) ?? 0)
        tableView.reloadData()
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { max(ids.count, 1) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "g") ?? UITableViewCell(style: .value1, reuseIdentifier: "g")
        if ids.isEmpty {
            cell.textLabel?.text = "لا يوجد"
        } else {
            let id = ids[indexPath.row]
            cell.textLabel?.text = "محادثة \(id)"
            let on = RafGramStore.shared.ghostOverride(peerId: id, accountPeerId: Int64(RafGramStore.shared.accountKey) ?? 0) ?? false
            cell.detailTextLabel?.text = on ? "شبح" : "عادي"
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.row < ids.count else { return }
        RafGramStore.shared.setGhostOverride(nil, peerId: ids[indexPath.row], accountPeerId: Int64(RafGramStore.shared.accountKey) ?? 0)
        tableView.reloadData()
    }
}

final class RafGramDecoyPINViewController: UITableViewController {
    init() { super.init(style: .insetGrouped); title = "رمز وهمي" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() { super.viewDidLoad(); RafGramAccessibility.prepare(self) }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "d") ?? UITableViewCell(style: .default, reuseIdentifier: "d")
        cell.textLabel?.text = "تعيين الرمز الوهمي"
        cell.accessoryType = .disclosureIndicator
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let alert = UIAlertController(title: "رمز وهمي", message: "يفتح خزنة فارغة", preferredStyle: .alert)
        alert.addTextField { $0.isSecureTextEntry = true; $0.keyboardType = .numberPad }
        alert.addAction(UIAlertAction(title: "حفظ", style: .default) { _ in
            RafGramWave3.setDecoyPIN(alert.textFields?.first?.text ?? "", accountKey: RafGramStore.shared.accountKey)
        })
        alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        present(alert, animated: true)
    }
}

final class RafGramFallbackPINViewController: UITableViewController {
    init() { super.init(style: .insetGrouped); title = "رمز احتياطي" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() { super.viewDidLoad(); RafGramAccessibility.prepare(self) }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "pin") ?? UITableViewCell(style: .value1, reuseIdentifier: "pin")
        cell.textLabel?.text = "تعيين رمز"
        cell.detailTextLabel?.text = RafGramWave2.hasFallbackPIN ? "معيّن" : "غير معيّن"
        cell.accessoryType = .disclosureIndicator
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let alert = UIAlertController(title: "رمز احتياطي", message: "أربعة أرقام على الأقل", preferredStyle: .alert)
        alert.addTextField { $0.isSecureTextEntry = true; $0.keyboardType = .numberPad }
        alert.addAction(UIAlertAction(title: "حفظ", style: .default) { _ in
            _ = RafGramWave2.setFallbackPIN(alert.textFields?.first?.text ?? "")
            tableView.reloadData()
        })
        alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        present(alert, animated: true)
    }
}
