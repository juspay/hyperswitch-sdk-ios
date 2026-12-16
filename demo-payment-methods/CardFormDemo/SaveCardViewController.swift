import HyperswitchPaymentMethods
import UIKit

// The screen for guide section 2.4, Save a card. The SDK code is in CardFormIntegration.swift.

final class SaveCardViewController: UIViewController {
    private let integration = CardFormIntegration()
    private let report = Report(nextRequest: .savedCard)
    private lazy var server = MerchantServer(report: report)
    private lazy var screen = CardScreenView(
        explanation: "The SDK draws the fields and keeps the card. The app only gets a token.",
        saveTitle: "Save card",
        onWhatHappened: { [weak self] in self?.showWhatHappened() }
    )
    private var activeField: CardElementType?
    private var brand: String?

    override func loadView() {
        view = screen
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Save a card"
        navigationItem.largeTitleDisplayMode = .never
        screen.saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        listenToTheForm()
        start()
    }

    /// Every attempt gets a new session and a new card form.
    private func start() {
        integration.release()
        activeField = nil
        brand = nil
        report.reset()
        screen.showLoading()
        Task {
            do {
                let vault = try await server.createSession().vaultDetails
                report.recordSetup(sessionConfiguration(for: vault))
                screen.showFields()
                integration.showCardForm(vault: vault, in: screen.stackView)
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
            self.brand = state.card.brand
            self.updateHint()
        }
        integration.onActiveField = { [weak self] field in
            self?.activeField = field?.elementType
            self?.updateHint()
            if let field = field { self?.screen.scrollToVisible(field) }
        }
        integration.onFormFailed = { [weak self] in self?.startAgain(after: .formFailed) }
    }

    private func updateHint() {
        let editing = activeField.map { "Editing: \($0.displayName)" }
        let detected = brand.map { "\($0) detected" }
        screen.setHint([editing, detected].compactMap { $0 }.joined(separator: " · "))
    }

    @objc private func saveTapped() {
        guard integration.canTokenize else { return }
        screen.setSaving(true)
        integration.tokenize(
            onSuccess: { [weak self] card in self?.showSaved(card) },
            onFailure: { [weak self] error in self?.showError(error) }
        )
    }

    private func showSaved(_ card: TokenizedCard) {
        screen.setSaving(false)
        report.record(card, status: integration.status)
        let summary = [card.card?.brand, card.card?.last4.map { "•••• \($0)" }].compactMap { $0 }.joined(separator: " ")
        startAgain(after: Notice(
            style: .success,
            title: "Card saved",
            message: summary,
            smallPrint: "Token: \(card.paymentMethodToken == nil ? "missing" : "present")",
            actionTitle: "Save another card"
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

private extension CardElementType {
    var displayName: String {
        switch self {
        case .cardNumber: return "card number"
        case .cardExpiry: return "expiry date"
        case .cardCvc: return "CVC"
        case .cardholderName: return "name on card"
        @unknown default: return rawValue
        }
    }
}
