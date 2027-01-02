import UIKit

/// Shared VoiceOver and Dynamic Type setup for RafGram screens.
enum RafGramAccessibility {
    static func prepare(_ controller: UITableViewController) {
        let table = controller.tableView!
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = max(table.estimatedRowHeight, 52)
        table.sectionHeaderHeight = UITableView.automaticDimension
        table.estimatedSectionHeaderHeight = 36
        controller.view.accessibilityViewIsModal = false
    }

    static func style(_ cell: UITableViewCell, label: String?, hint: String? = nil) {
        cell.textLabel?.font = .preferredFont(forTextStyle: .body)
        cell.textLabel?.adjustsFontForContentSizeCategory = true
        cell.textLabel?.numberOfLines = 0
        cell.detailTextLabel?.font = .preferredFont(forTextStyle: .subheadline)
        cell.detailTextLabel?.adjustsFontForContentSizeCategory = true
        cell.detailTextLabel?.numberOfLines = 0
        if let label, !label.isEmpty {
            cell.accessibilityLabel = label
        }
        if let hint, !hint.isEmpty {
            cell.accessibilityHint = hint
        }
    }
}
