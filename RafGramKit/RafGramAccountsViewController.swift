import UIKit

final class RafGramAccountsViewController: UITableViewController {
    private var rows: [RafGramAccountRow] = []
    private var avatarCache: [Int64: UIImage] = [:]

    init() {
        super.init(style: .insetGrouped)
        title = "كل الحسابات"
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "دخول QR", style: .plain, target: self, action: #selector(openQR))
    }

    @objc private func openQR() {
        RafGramAccountsBridge.beginQRLogin?()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        RafGramAccessibility.prepare(self)
        navigationItem.rightBarButtonItem?.accessibilityLabel = "دخول برمز QR"
        navigationItem.rightBarButtonItem?.accessibilityHint = "يفتح شاشة إضافة حساب تيليغرام، وفيها رمز QR"
    }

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
            cell.imageView?.image = nil
            cell.accessoryType = .none
            return cell
        }
        let row = rows[indexPath.row]
        cell.textLabel?.text = row.title
        cell.textLabel?.font = .preferredFont(forTextStyle: .body)
        cell.textLabel?.adjustsFontForContentSizeCategory = true
        var detail = row.username.isEmpty ? "" : "@\(row.username)"
        if !row.phone.isEmpty {
            let phone = RafGramStore.shared.isOn(.streamerMode) ? RafGramWave3.maskedPhone(row.phone) : row.phone
            detail += (detail.isEmpty ? "" : " · ") + phone
        }
        if row.unread > 0 {
            detail += (detail.isEmpty ? "" : " · ") + "\(row.unread)"
        }
        if row.sleeping { detail += (detail.isEmpty ? "" : " · ") + "نائم" }
        if row.isPrimary { detail += (detail.isEmpty ? "" : " · ") + "الحالي" }
        cell.detailTextLabel?.text = detail
        cell.detailTextLabel?.font = .preferredFont(forTextStyle: .subheadline)
        cell.detailTextLabel?.adjustsFontForContentSizeCategory = true
        let fallback = RafGramAccountAvatar.image(initials: row.initials.isEmpty ? String(row.title.prefix(1)) : row.initials)
        cell.imageView?.image = avatarCache[row.recordId] ?? fallback
        cell.imageView?.isAccessibilityElement = false
        let peerId = row.recordId
        if avatarCache[peerId] == nil {
            RafGramAccountsBridge.loadAvatar?(peerId) { [weak self, weak cell] data in
                guard let data, let image = UIImage(data: data) else { return }
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.avatarCache[peerId] = image
                    // A reused cell may now show another account: only
                    // paint when it still represents this peer.
                    guard let cell, let path = self.tableView.indexPath(for: cell),
                          self.rows.indices.contains(path.row),
                          self.rows[path.row].recordId == peerId else { return }
                    cell.imageView?.image = image
                    cell.setNeedsLayout()
                }
            }
        }
        cell.accessibilityLabel = [row.title, detail].filter { !$0.isEmpty }.joined(separator: "، ")
        cell.accessibilityHint = row.isPrimary ? "الحساب الحالي" : "اضغط للتبديل"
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
