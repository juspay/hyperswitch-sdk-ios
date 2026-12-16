import HyperswitchPaymentMethods
import UIKit

// The screen for guide section 2.5, CVC for a saved card. The SDK code is in CardFormIntegration.swift.

final class SavedCardCvcViewController: UIViewController {
    private let integration = CardFormIntegration()
    private let report = Report(nextRequest: .savedCardWithCvc)
    private lazy var server = MerchantServer(report: report)
    private lazy var screen = CardScreenView(
        explanation: "Pick a saved card and enter its CVC. The app gets a token for the CVC.",
        saveTitle: "Continue",
        onWhatHappened: { [weak self] in self?.showWhatHappened() }
    )
    private var entries: [SavedCardEntry] = []
    private var cardButtons: [UIButton] = []

    override func loadView() {
        view = screen
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "CVC for a saved card"
        navigationItem.largeTitleDisplayMode = .never
        screen.saveButton.addTarget(self, action: #selector(continueTapped), for: .touchUpInside)
        listenToTheForm()
        start()
    }

    /// Every attempt gets a new session and a new card form.
    private func start() {
        integration.release()
        report.reset()
        screen.showLoading()
        Task {
            do {
                let reply = try await server.savedCards()
                entries = reply.entries.filter { $0.card != nil }
                guard let first = entries.first else { return startAgain(after: .noSavedCards) }
                report.recordSetup(sessionConfiguration(for: reply.vaultDetails))
                screen.showFields()
                showCardList()
                integration.showCvcForm(
                    vault: reply.vaultDetails,
                    paymentMethodToken: first.paymentMethodToken,
                    cardNetwork: first.cardNetwork,
                    in: screen.stackView
                )
            } catch {
                startAgain(after: (error as? ServerError ?? .unreachable).notice)
            }
        }
    }

    private func listenToTheForm() {
        integration.onEvent = { [weak self] event in
            self?.report.record(event, status: self?.integration.status)
        }
        integration.onChange = { [weak self] state in
            guard let self = self else { return }
            self.screen.saveButton.isEnabled = self.integration.canTokenize
            self.report.record(state)
        }
        integration.onActiveField = { [weak self] field in
            if let field = field { self?.screen.scrollToVisible(field) }
        }
        integration.onFormFailed = { [weak self] in self?.startAgain(after: .formFailed) }
    }

    // MARK: - The list of saved cards

    private func showCardList() {
        cardButtons = entries.enumerated().map { index, entry in
            var configuration = UIButton.Configuration.plain()
            configuration.title = entry.title
            configuration.subtitle = entry.subtitle
            configuration.imagePadding = 12
            configuration.titleAlignment = .leading
            configuration.baseForegroundColor = .label
            configuration.subtitleTextAttributesTransformer = .secondaryLabel
            configuration.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0)
            let button = UIButton(
                configuration: configuration,
                primaryAction: UIAction { [weak self] _ in self?.select(index) }
            )
            button.contentHorizontalAlignment = .leading
            button.configurationUpdateHandler = { button in
                button.configuration?.image = UIImage(systemName: button.isSelected ? "checkmark.circle.fill" : "circle")?
                    .withTintColor(button.isSelected ? .systemBlue : .tertiaryLabel, renderingMode: .alwaysOriginal)
                button.configuration?.background.backgroundColor = .clear
            }
            return button
        }
        cardButtons.first?.isSelected = true
        cardButtons.forEach(screen.stackView.addArrangedSubview)
    }

    private func select(_ index: Int) {
        guard !cardButtons[index].isSelected else { return }
        for (position, button) in cardButtons.enumerated() {
            button.isSelected = position == index
        }
        let entry = entries[index]
        integration.updateCvcField(paymentMethodToken: entry.paymentMethodToken, cardNetwork: entry.cardNetwork)
        report.record("cvcField.update: \(entry.title)", status: integration.status)
    }

    // MARK: - The result

    @objc private func continueTapped() {
        guard integration.canTokenize else { return }
        screen.setSaving(true)
        integration.tokenize(
            onSuccess: { [weak self] card in self?.showCollected(card) },
            onFailure: { [weak self] error in self?.showError(error) }
        )
    }

    private func showCollected(_ card: TokenizedCard) {
        screen.setSaving(false)
        report.record(card, status: integration.status)
        let selected = cardButtons.firstIndex { $0.isSelected }.map { entries[$0].title }
        startAgain(after: Notice(
            style: .success,
            title: "CVC collected",
            message: selected ?? "",
            smallPrint: "Token: \(card.tokens.isEmpty ? "missing" : "present")",
            actionTitle: "Use a saved card again"
        ))
    }

    private func showError(_ error: TokenizeError) {
        screen.setSaving(false)
        report.record(error, status: integration.status)
        if error.needsNewSession {
            startAgain(after: error.notice)
        } else {
            screen.saveButton.isEnabled = integration.canTokenize
            screen.showBelowFields(error.notice)
        }
    }

    private func startAgain(after notice: Notice) {
        integration.release()
        screen.showInsteadOfFields(notice) { [weak self] in self?.start() }
    }

    private func showWhatHappened() {
        present(ReportViewController(report: report), animated: true)
    }
}

private extension SavedCardEntry {
    var title: String {
        "\(card?.cardNetwork ?? "Card") •••• \(card?.last4 ?? "")"
    }

    var subtitle: String? {
        guard let month = card?.expiryMonth, let year = card?.expiryYear else { return nil }
        return "Expires \(month)/\(year.suffix(2))"
    }
}
