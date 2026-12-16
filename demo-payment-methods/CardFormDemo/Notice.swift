import HyperswitchPaymentMethods
import UIKit

/// A message for the customer, in our own words.
struct Notice {
    enum Style { case success, info, warning }

    var style = Style.warning
    let title: String
    let message: String
    var smallPrint: String? = nil
    var actionTitle: String? = nil
}

extension Notice {
    static let formFailed = Notice(
        title: "The card form could not start",
        message: "Start again with a new session.",
        actionTitle: "Start again"
    )

    static let noSavedCards = Notice(
        style: .info,
        title: "No saved cards yet",
        message: "This customer has no saved cards to show: in the sandbox, a card that was only tokenized is not listed.",
        smallPrint: "The server's DEMO_CUSTOMER_ID sets the customer.",
        actionTitle: "Check again"
    )
}

extension TokenizeError {
    var notice: Notice {
        let (title, message): (String, String)
        switch code {
        case "validation_error", "incomplete_field_set":
            (title, message) = ("Check the card details", "A field is empty or not correct.")
        case "sdk_not_ready", "tokenize_in_progress":
            (title, message) = ("One moment", "The card form is still busy. Try again in a few seconds.")
        case "tokenization_failed", "invalid_session", "session_consumed":
            (title, message) = ("This session has ended", "It cannot be used any more. Start again with a new one.")
        case "unknown_outcome":
            (title, message) = ("We could not confirm the result", "The card may have been saved. Check your saved cards before you try again.")
        default:
            (title, message) = ("The card form is not available", "Start again with a new session.")
        }
        return Notice(
            title: title,
            message: message,
            smallPrint: "Code: \(code)",
            actionTitle: needsNewSession ? "Start again" : nil
        )
    }
}

extension ServerError {
    var notice: Notice {
        switch self {
        case .unreachable:
            return Notice(
                title: "The demo server is not answering",
                message: "Start it on this Mac, then try again.",
                smallPrint: "http://localhost:5391",
                actionTitle: "Try again"
            )
        case .failed(let status):
            return Notice(
                title: "The session could not be created",
                message: "The server answered, but without a session. See \"What happened\" for the reply.",
                smallPrint: "HTTP \(status)",
                actionTitle: "Try again"
            )
        }
    }
}

final class NoticeView: UIView {
    private let icon = UIImageView()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private let smallPrintLabel = UILabel()
    private let button = UIButton(configuration: .filled())
    private var action: (() -> Void)?

    init() {
        super.init(frame: .zero)
        isHidden = true
        backgroundColor = .secondarySystemGroupedBackground
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous

        let labels: [(UILabel, UIFont.TextStyle, UIColor)] = [
            (titleLabel, .headline, .label),
            (messageLabel, .subheadline, .label),
            (smallPrintLabel, .caption1, .secondaryLabel),
        ]
        for (label, style, color) in labels {
            label.font = .preferredFont(forTextStyle: style)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = color
            label.numberOfLines = 0
        }
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .title2)
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.configuration?.buttonSize = .large
        button.configuration?.cornerStyle = .large
        button.addAction(UIAction { [weak self] _ in self?.action?() }, for: .touchUpInside)

        let text = UIStackView(arrangedSubviews: [titleLabel, messageLabel, smallPrintLabel])
        text.axis = .vertical
        text.spacing = 4
        let header = UIStackView(arrangedSubviews: [icon, text])
        header.alignment = .top
        header.spacing = 12
        let content = UIStackView(arrangedSubviews: [header, button])
        content.axis = .vertical
        content.spacing = 16
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ notice: Notice, action: (() -> Void)?) {
        let (symbol, color): (String, UIColor)
        switch notice.style {
        case .success: (symbol, color) = ("checkmark.circle.fill", .systemGreen)
        case .info: (symbol, color) = ("info.circle.fill", .systemBlue)
        case .warning: (symbol, color) = ("exclamationmark.triangle.fill", .systemOrange)
        }
        icon.image = UIImage(systemName: symbol)
        icon.tintColor = color
        titleLabel.text = notice.title
        messageLabel.text = notice.message
        smallPrintLabel.text = notice.smallPrint
        smallPrintLabel.isHidden = notice.smallPrint == nil
        button.configuration?.title = notice.actionTitle
        button.isHidden = notice.actionTitle == nil
        self.action = action
        isHidden = false
        UIAccessibility.post(notification: .layoutChanged, argument: titleLabel)
    }
}
