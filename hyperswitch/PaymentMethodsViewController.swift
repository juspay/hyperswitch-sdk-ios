//
//  PaymentMethodsViewController.swift
//  hyperswitch
//
//  Created by Harshit Srivastava on 21/09/26.
//

import Hyperswitch
import HyperswitchPaymentMethods
import UIKit

/// Payment Methods SDK demo: three card fields placed by this screen, among its own views,
/// acting as one form. It saves the card on a payment method session, or, made with `pays`,
/// pays a payment with it.
final class PaymentMethodsViewController: UIViewController {

    private let backendUrl = URL(string: "http://localhost:5252")!

    private let pays: Bool
    private var cardForm: CardForm?

    private let stack = UIStackView()
    private let statusLabel = UILabel()
    private var tokenizeButton = UIButton(configuration: .filled())

    init(pays: Bool = false) {
        self.pays = pays
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        ])

        statusLabel.numberOfLines = 0
        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.textColor = .secondaryLabel
        statusLabel.text = pays ? "Creating a payment…" : "Creating a payment method session…"

        tokenizeButton.configuration?.title = pays ? "Pay" : "Tokenize"
        tokenizeButton.isEnabled = false
        tokenizeButton.addTarget(self, action: pays ? #selector(pay) : #selector(tokenize), for: .touchUpInside)

        Task { pays ? await createPayment() : await start() }
    }

    private func start() async {
        do {
            let json = try await NetworkUtility.postData(
                to: "/create-payment-method-session",
                body: [:],
                baseUrl: backendUrl
            )
            guard let publishableKey = json["publishableKey"] as? String,
                let sdkAuthorization = json["sdkAuthorization"] as? String
            else {
                statusLabel.text = "The server did not return a session: \(json)"
                return
            }

            let hyperswitch = Hyperswitch(configuration: HyperswitchConfiguration(publishableKey: publishableKey))
            let session = hyperswitch.initPaymentMethodSession(
                configuration: PaymentMethodSessionConfiguration(sdkAuthorization: sdkAuthorization)
            )
            show(session.createCardForm())
        } catch {
            stack.addArrangedSubview(statusLabel)
            statusLabel.text = "Could not reach the demo server: \(error.localizedDescription)"
        }
    }

    /// The same form and fields, made from a payment session: they pay instead of saving.
    private func createPayment() async {
        do {
            let json = try await NetworkUtility.fetchData(from: "/create-payment-intent", baseUrl: backendUrl)
            guard let publishableKey = json["publishableKey"] as? String,
                let sdkAuthorization = json["sdkAuthorization"] as? String
            else {
                statusLabel.text = "The server did not return a payment: \(json)"
                return
            }

            let hyperswitch = Hyperswitch(
                configuration: HyperswitchConfiguration(
                    publishableKey: publishableKey,
                    profileId: json["profileId"] as? String
                )
            )
            let session = await hyperswitch.initPaymentSession(
                configuration: PaymentSessionConfiguration(sdkAuthorization: sdkAuthorization)
            )
            show(session.createCardForm())
        } catch {
            stack.addArrangedSubview(statusLabel)
            statusLabel.text = "Could not reach the demo server: \(error.localizedDescription)"
        }
    }

    private func show(_ form: CardForm) {
        cardForm = form

        let number = form.cardNumberField(CardFieldOptions(placeholder: "Card number"))
        let expiry = form.cardExpiryField()
        let cvc = form.cardCvcField()

        let row = UIStackView(arrangedSubviews: [expiry, cvc])
        row.axis = .horizontal
        row.spacing = 12
        row.distribution = .fillEqually

        /// The labels are this screen's own views, between the SDK's fields.
        [
            heading("Card details"),
            number,
            caption("Your card is stored securely."),
            row,
            tokenizeButton,
            statusLabel,
        ].forEach(stack.addArrangedSubview)

        form.onReady = { [weak self] in self?.statusLabel.text = "Form ready." }
        form.onError = { [weak self] error in self?.statusLabel.text = "Form error: \(error.message)" }
        form.onChange = { [weak self] state in
            self?.tokenizeButton.isEnabled = state.isComplete && state.isValid
        }
    }

    @objc private func tokenize() {
        guard let form = cardForm else { return }
        tokenizeButton.isEnabled = false
        statusLabel.text = "Tokenizing…"
        Task {
            switch await form.tokenize() {
            case .success(let card):
                statusLabel.text = "Token: \(card.paymentMethodToken ?? card.tokens.description)"
            case .failure(let error):
                statusLabel.text = "Failed (\(error.code)): \(error.message)"
                tokenizeButton.isEnabled = true
            }
        }
    }

    @objc private func pay() {
        guard let form = cardForm else { return }
        tokenizeButton.isEnabled = false
        statusLabel.text = "Paying…"
        Task {
            switch await form.confirmPayment() {
            case .completed(let data):
                statusLabel.text = "Payment: \(data)"
            case .canceled(let data):
                statusLabel.text = "Payment cancelled: \(data)"
                tokenizeButton.isEnabled = true
            case .failed(let error):
                statusLabel.text = "Failed (\((error as NSError).domain)): \(error.localizedDescription)"
                tokenizeButton.isEnabled = true
            }
        }
    }

    private func heading(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .headline)
        return label
    }

    private func caption(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabel
        return label
    }
}
