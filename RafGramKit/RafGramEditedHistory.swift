// RafGram — edited-message history sheet, opened from the message
// context menu (patch 0019). Light by design: nothing is decrypted
// while scrolling or rendering badges; only when the user explicitly
// asks, and then only the files matching this one message, on a
// background queue.

import UIKit

public enum RafGramEditedHistory {
    public static func present(peerId: Int64, messageId: Int32,
                               accountPeerId: Int64, currentText: String) {
        let controller = RafGramEditedHistoryViewController(
            peerId: peerId, messageId: messageId,
            accountPeerId: accountPeerId, currentText: currentText)
        let navigation = UINavigationController(rootViewController: controller)
        navigation.modalPresentationStyle = .pageSheet
        guard let top = topViewController() else { return }
        top.present(navigation, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow }
            ?? scenes.flatMap(\.windows).first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

private final class RafGramEditedHistoryViewController: UITableViewController {
    /// One formatter for every cell (main thread only): allocating a
    /// DateFormatter per cell is a classic scroll stall.
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ar_IQ")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    private let peerId: Int64
    private let messageId: Int32
    private let accountPeerId: Int64
    private let currentText: String
    private var versions: [RafGramStore.ArchiveEntry] = []
    private var loaded = false

    init(peerId: Int64, messageId: Int32, accountPeerId: Int64, currentText: String) {
        self.peerId = peerId
        self.messageId = messageId
        self.accountPeerId = accountPeerId
        self.currentText = currentText
        super.init(style: .insetGrouped)
        title = "سجل التعديلات"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.semanticContentAttribute = .forceRightToLeft
        tableView.semanticContentAttribute = .forceRightToLeft
        tableView.backgroundColor = .systemGroupedBackground
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "version")
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 90
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close, target: self, action: #selector(close))
        // Targeted decrypt of this message's versions only, off-main.
        let peerId = peerId, messageId = messageId, accountPeerId = accountPeerId
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let found = RafGramStore.shared.editedHistory(
                peerId: peerId, messageId: messageId, accountPeerId: accountPeerId)
            DispatchQueue.main.async {
                self?.versions = found
                self?.loaded = true
                self?.tableView.reloadData()
            }
        }
    }

    @objc private func close() { dismiss(animated: true) }

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        loaded ? max(versions.count, 1) : 1
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "version", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.textProperties.numberOfLines = 0
        content.secondaryTextProperties.numberOfLines = 0
        if !loaded {
            content.text = "جارٍ التحميل…"
        } else if versions.isEmpty {
            content.text = "لا نسخ سابقة محفوظة"
            content.secondaryText = "التعديلات التي حدثت قبل تثبيت RafGram أو قبل تشغيل «المعدّلة» لا يمكن استرجاعها."
        } else {
            let entry = versions[indexPath.row]
            content.text = entry.editedFromText ?? entry.text
            content.secondaryText = "قبل التعديل • \(Self.dateFormatter.string(from: entry.capturedAt))"
        }
        cell.contentConfiguration = content
        cell.selectionStyle = .none
        return cell
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "النسخ السابقة"
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        currentText.isEmpty ? nil : "الحالية: \(currentText)"
    }
}
