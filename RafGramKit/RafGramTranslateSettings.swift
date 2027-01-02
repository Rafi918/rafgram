import UIKit

final class RafGramTranslateSettingsController: UITableViewController {
    init() { super.init(style: .insetGrouped); title = "الترجمة" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 52
        RafGramAccessibility.prepare(self)
        view.semanticContentAttribute = .forceRightToLeft
        tableView.semanticContentAttribute = .forceRightToLeft
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        [4, 3, max(RafGramTranslate.enabledChats(accountPeerId: Int64(RafGramStore.shared.accountKey) ?? 0).count, 1)][section]
    }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["الترجمة", "السحابة", "المحادثات"][section]
    }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        section == 1 ? "النص يطلع من جهازك. استخدم عنواناً متوافقاً مع OpenAI أو Groq أو Gemini. المحادثات السرية على الجهاز فقط. الترجمة على الجهاز تحتاج iOS 18." : (section == 0 ? "الكردية قد لا تتوفر في حزم آبل على الجهاز." : nil)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "t") ?? UITableViewCell(style: .value1, reuseIdentifier: "t")
        cell.accessoryView = nil
        cell.accessoryType = .disclosureIndicator
        let prefs = RafGramTranslate.prefs()
        if indexPath.section == 0 {
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = "اللغة"
                cell.detailTextLabel?.text = prefs.targetLang
            case 1:
                cell.textLabel?.text = "المحرك"
                cell.detailTextLabel?.text = prefs.engine == "cloud" ? "مفتاحك" : "على الجهاز"
            case 2:
                cell.textLabel?.text = "ترجمة قبل الإرسال"
                let toggle = UISwitch(); toggle.isOn = prefs.outgoingPreview
                toggle.addTarget(self, action: #selector(outgoingChanged(_:)), for: .valueChanged)
                cell.accessoryView = toggle
                cell.accessoryType = .none
            default:
                cell.textLabel?.text = "لا تترجم"
                cell.detailTextLabel?.text = prefs.skipLanguages.joined(separator: " ")
            }
        } else if indexPath.section == 1 {
            cell.textLabel?.text = ["مفتاح API", "عنوان الخدمة", "اللهجة العراقية"][indexPath.row]
            if indexPath.row == 2 {
                let toggle = UISwitch(); toggle.isOn = prefs.iraqiStyle
                toggle.addTarget(self, action: #selector(iraqiChanged(_:)), for: .valueChanged)
                cell.accessoryView = toggle
                cell.accessoryType = .none
            } else if indexPath.row == 0 {
                cell.detailTextLabel?.text = RafGramTranslate.cloudKey() == nil ? "غير محفوظ" : "محفوظ"
            } else {
                cell.detailTextLabel?.text = "قابل للتعديل"
            }
        } else {
            let chats = RafGramTranslate.enabledChats(accountPeerId: Int64(RafGramStore.shared.accountKey) ?? 0)
            cell.textLabel?.text = chats.isEmpty ? "لا محادثات" : "محادثة \(chats[indexPath.row])"
            cell.accessoryType = .none
        }
        return cell
    }

    @objc private func outgoingChanged(_ sender: UISwitch) {
        var prefs = RafGramTranslate.prefs(); prefs.outgoingPreview = sender.isOn; RafGramTranslate.setPrefs(prefs)
    }
    @objc private func iraqiChanged(_ sender: UISwitch) {
        var prefs = RafGramTranslate.prefs(); prefs.iraqiStyle = sender.isOn; RafGramTranslate.setPrefs(prefs)
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 && indexPath.row == 0 {
            pick("اللغة", RafGramTranslate.supportedTargets) { value in
                var prefs = RafGramTranslate.prefs(); prefs.targetLang = value; RafGramTranslate.setPrefs(prefs)
            }
        } else if indexPath.section == 0 && indexPath.row == 1 {
            pick("المحرك", ["device", "cloud"]) { value in
                var prefs = RafGramTranslate.prefs(); prefs.engine = value; RafGramTranslate.setPrefs(prefs)
            }
        } else if indexPath.section == 0 && indexPath.row == 3 {
            pick("لا تترجم", ["ar", "en", "fa", "tr"]) { value in
                var prefs = RafGramTranslate.prefs()
                if !prefs.skipLanguages.contains(value) { prefs.skipLanguages.append(value) }
                RafGramTranslate.setPrefs(prefs)
            }
        } else if indexPath.section == 1 && indexPath.row == 1 {
            let alert = UIAlertController(title: "عنوان الخدمة", message: "OpenAI أو Groq أو Gemini المتوافق", preferredStyle: .alert)
            alert.addTextField { $0.text = RafGramTranslate.cloudEndpoint() }
            alert.addAction(UIAlertAction(title: "حفظ", style: .default) { _ in
                RafGramTranslate.setCloudEndpoint(alert.textFields?.first?.text ?? "")
                self.tableView.reloadData()
            })
            alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
            present(alert, animated: true)
        } else if indexPath.section == 1 && indexPath.row == 0 {
            let alert = UIAlertController(title: "مفتاح API", message: "ينحفظ على جهازك فقط", preferredStyle: .alert)
            alert.addTextField { $0.isSecureTextEntry = true }
            alert.addAction(UIAlertAction(title: "حفظ", style: .default) { _ in
                _ = RafGramTranslate.setCloudKey(alert.textFields?.first?.text ?? "")
                self.tableView.reloadData()
            })
            alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
            present(alert, animated: true)
        }
    }

    private func pick(_ title: String, _ values: [String], chosen: @escaping (String) -> Void) {
        let sheet = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)
        for value in values {
            sheet.addAction(UIAlertAction(title: value, style: .default) { _ in
                chosen(value)
                self.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        present(sheet, animated: true)
    }
}
