import UIKit

/// The layout both card screens share: an explanation, a card with the fields, a button, a message
/// and the way to "What happened". It knows nothing about the SDK.
final class CardScreenView: UIView {
    /// The fields go here.
    let stackView = UIStackView()
    let saveButton = UIButton(configuration: .filled())

    private let hintLabel = UILabel()
    private let scrollView = UIScrollView()
    private let card = UIView()
    private let notice = NoticeView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let saveTitle: String

    init(explanation: String, saveTitle: String, onWhatHappened: @escaping () -> Void) {
        self.saveTitle = saveTitle
        super.init(frame: .zero)
        backgroundColor = .systemGroupedBackground

        let explanationLabel = UILabel()
        explanationLabel.text = explanation
        explanationLabel.textColor = .secondaryLabel

        for (label, style) in [(explanationLabel, UIFont.TextStyle.subheadline), (hintLabel, .footnote)] {
            label.font = .preferredFont(forTextStyle: style)
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
        }
        hintLabel.textColor = .secondaryLabel

        stackView.axis = .vertical
        stackView.spacing = 12

        let cardContent = UIStackView(arrangedSubviews: [spinner, stackView, hintLabel])
        cardContent.axis = .vertical
        cardContent.spacing = 12
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 16
        card.layer.cornerCurve = .continuous
        card.addSubview(cardContent)

        saveButton.configuration?.title = saveTitle
        saveButton.configuration?.buttonSize = .large
        saveButton.configuration?.cornerStyle = .large
        saveButton.configuration?.imagePadding = 8

        var whatHappened = UIButton.Configuration.filled()
        whatHappened.baseBackgroundColor = .secondarySystemGroupedBackground
        whatHappened.baseForegroundColor = .tintColor
        whatHappened.title = "What happened"
        whatHappened.subtitle = "Server calls, SDK events and the result"
        whatHappened.image = UIImage(systemName: "list.bullet.rectangle")
        whatHappened.imagePadding = 12
        whatHappened.titleAlignment = .leading
        whatHappened.buttonSize = .large
        whatHappened.background.cornerRadius = 16
        whatHappened.cornerStyle = .fixed
        whatHappened.subtitleTextAttributesTransformer = .secondaryLabel
        let whatHappenedButton = UIButton(
            configuration: whatHappened,
            primaryAction: UIAction { _ in onWhatHappened() }
        )
        whatHappenedButton.contentHorizontalAlignment = .leading

        let content = UIStackView(arrangedSubviews: [explanationLabel, card, notice, saveButton, whatHappenedButton])
        content.axis = .vertical
        content.spacing = 16
        scrollView.keyboardDismissMode = .interactive
        scrollView.addSubview(content)
        addSubview(scrollView)

        for view in [cardContent, content, scrollView] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            cardContent.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            cardContent.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
            cardContent.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            cardContent.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),

            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 8),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            content.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),

            // The screen ends where the keyboard starts, so the keyboard never covers a field.
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: keyboardLayoutGuide.topAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: - States

    func showLoading() {
        removeFields()
        card.isHidden = false
        spinner.startAnimating()
        setHint("Starting a secure session…")
        hintLabel.textAlignment = .center
        notice.isHidden = true
        saveButton.isHidden = true
    }

    func showFields() {
        spinner.stopAnimating()
        setHint("")
        hintLabel.textAlignment = .natural
        saveButton.isHidden = false
        saveButton.isEnabled = false
    }

    /// Removes the fields too: the SDK clears the card once the form and its fields are released.
    func showInsteadOfFields(_ message: Notice, action: @escaping () -> Void) {
        removeFields()
        card.isHidden = true
        saveButton.isHidden = true
        notice.show(message, action: action)
    }

    func showBelowFields(_ message: Notice) {
        notice.show(message, action: nil)
    }

    /// One line under the fields, for the field events.
    func setHint(_ text: String) {
        hintLabel.text = text
        hintLabel.isHidden = text.isEmpty
    }

    func setSaving(_ isSaving: Bool) {
        saveButton.configuration?.showsActivityIndicator = isSaving
        saveButton.configuration?.title = isSaving ? "Please wait…" : saveTitle
        stackView.isUserInteractionEnabled = !isSaving
        if isSaving {
            saveButton.isEnabled = false
            notice.isHidden = true
            endEditing(true)
        }
    }

    func scrollToVisible(_ field: UIView) {
        scrollView.scrollRectToVisible(field.convert(field.bounds, to: scrollView).insetBy(dx: 0, dy: -24), animated: true)
    }

    private func removeFields() {
        stackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
    }
}

extension UIConfigurationTextAttributesTransformer {
    static let secondaryLabel = UIConfigurationTextAttributesTransformer { attributes in
        var attributes = attributes
        attributes.foregroundColor = .secondaryLabel
        return attributes
    }
}
