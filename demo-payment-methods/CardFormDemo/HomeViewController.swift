import UIKit

/// The two flows of the guide.
final class HomeViewController: UITableViewController {
    private struct Flow {
        let title: String
        let explanation: String
        let symbol: String
        let makeScreen: () -> UIViewController
    }

    private let flows = [
        Flow(
            title: "Save a card",
            explanation: "Collect a new card and get a token for it",
            symbol: "creditcard",
            makeScreen: { SaveCardViewController() }
        ),
        Flow(
            title: "CVC for a saved card",
            explanation: "Ask only for the CVC of a card saved before",
            symbol: "lock.shield",
            makeScreen: { SavedCardCvcViewController() }
        ),
    ]

    private let hasPublishableKey = !HyperswitchKeys.publishableKey.isEmpty

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Card Form Demo"
        navigationItem.backButtonTitle = "Home"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "flow")
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        flows.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "Hyperswitch sandbox"
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        hasPublishableKey
            ? "Test card: 4242 4242 4242 4242, any future date, any CVC. The demo stops at the token: no payment is made."
            : "The publishable key is missing. Copy Config.example.xcconfig to Config.xcconfig, add your sandbox values, then generate and run the project again."
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let flow = flows[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "flow", for: indexPath)
        var content = UIListContentConfiguration.subtitleCell()
        content.text = flow.title
        content.textProperties.font = .preferredFont(forTextStyle: .headline)
        content.secondaryText = flow.explanation
        content.secondaryTextProperties.color = .secondaryLabel
        content.image = UIImage(systemName: flow.symbol)
        content.textToSecondaryTextVerticalPadding = 4
        content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 8)
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        cell.isUserInteractionEnabled = hasPublishableKey
        cell.contentView.alpha = hasPublishableKey ? 1 : 0.4
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        navigationController?.pushViewController(flows[indexPath.row].makeScreen(), animated: true)
    }
}
