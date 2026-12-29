import Foundation
import UIKit
import YoruSettings

public final class YoruEditHistoryController: UITableViewController {
    public struct Version {
        let date: Int32
        let text: String

        public init(date: Int32, text: String) {
            self.date = date
            self.text = text
        }
    }

    private let lang: String
    private let copyTitle: String
    private let versions: [Version]
    private let dateFormatter: DateFormatter

    public init(lang: String, copyTitle: String, versions: [Version]) {
        self.lang = lang
        self.copyTitle = copyTitle
        self.versions = versions
        self.dateFormatter = DateFormatter()
        self.dateFormatter.dateStyle = .medium
        self.dateFormatter.timeStyle = .medium
        super.init(style: .insetGrouped)
        self.title = yoruText("menu.history", lang)
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    override public func viewDidLoad() {
        super.viewDidLoad()
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.donePressed))
        self.tableView.register(UITableViewCell.self, forCellReuseIdentifier: "version")
    }

    @objc private func donePressed() {
        self.dismiss(animated: true)
    }

    override public func numberOfSections(in tableView: UITableView) -> Int {
        return self.versions.count
    }

    override public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return 1
    }

    override public func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        let date = self.dateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(self.versions[section].date)))
        return section == 0 ? "\(yoruText("menu.current", self.lang)) \u{00B7} \(date)" : date
    }

    override public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "version", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = self.versions[indexPath.section].text
        content.textProperties.numberOfLines = 0
        cell.contentConfiguration = content
        cell.selectionStyle = .none
        return cell
    }

    override public func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        let text = self.versions[indexPath.section].text
        let copyTitle = self.copyTitle
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil, actionProvider: { _ in
            return UIMenu(children: [
                UIAction(title: copyTitle, image: UIImage(systemName: "doc.on.doc"), handler: { _ in
                    UIPasteboard.general.string = text
                })
            ])
        })
    }
}
