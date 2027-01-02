import UIKit

final class RafGramAccountsViewController: UITableViewController {
    private var rows: [RafGramAccountRow] = []

    init() {
        super.init(style: .insetGrouped)
        title = "كل الحسابات"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if let refresh = RafGramAccountsBridge.refresh {
            refresh { [weak self] in self?.reload() }
        } else {
            reload()
        }
    }

    private func reload() {
        rows = RafGramAccountsBridge.list?() ?? []
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(rows.count, 1)
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "اضغط للتبديل. اضغط مطولاً لإبقاء الحساب صاحياً أو لإراحته. الحساب الحالي لا ينام."
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "a") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "a")
        guard !rows.isEmpty else {
            cell.textLabel?.text = "لا حسابات بعد"
            cell.detailTextLabel?.text = nil
            cell.selectionStyle = .none
            return cell
        }
        let row = rows[indexPath.row]
        cell.textLabel?.text = row.title
        var detail = row.username.isEmpty ? "" : "@\(row.username)"
        if row.unread > 0 {
            detail += (detail.isEmpty ? "" : " · ") + "\(row.unread)"
        }
        if row.sleeping { detail += (detail.isEmpty ? "" : " · ") + "نائم" }
        if row.isPrimary { detail += (detail.isEmpty ? "" : " · ") + "الحالي" }
        cell.detailTextLabel?.text = detail
        cell.accessoryType = row.isPrimary ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.row < rows.count else { return }
        let row = rows[indexPath.row]
        if !row.isPrimary {
            RafGramAccountsBridge.switchTo?(row.recordId)
        }
    }

    override func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        guard indexPath.row < rows.count else { return nil }
        let row = rows[indexPath.row]
        guard !row.isPrimary else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
            let title = row.sleeping ? "إيقاظ" : "إراحة"
            let action = UIAction(title: title) { [weak self] _ in
                let sleeping = !row.sleeping
                if sleeping && RafGramAccountsBridge.awakeCount(rows: self?.rows ?? []) <= 1 {
                    return
                }
                if !sleeping && RafGramAccountsBridge.awakeCount(rows: self?.rows ?? []) >= 5 {
                    return
                }
                RafGramAccountsBridge.setSleeping?(row.recordId, sleeping)
                self?.reload()
            }
            return UIMenu(children: [action])
        }
    }
}
