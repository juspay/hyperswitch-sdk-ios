//
//  PaymentMethodsViewController.swift
//  hyperswitch
//
//  Created by Harshit Srivastava on 21/09/26.
//

import Hyperswitch
import HyperswitchPaymentMethods
import UIKit

/// Payment Methods SDK demo. The SDK only saves the card and returns a token; "Pay with this
/// token" then plays the merchant's server, which confirms a payment with it (demo server's
/// /confirm-with-token).
final class PaymentMethodsViewController: UIViewController {

    private let backendUrl = URL(string: "http://localhost:5252")!

    private var cardForm: CardForm?
    private var savedToken: String?

    private let stack = UIStackView()
    private let statusLabel = UILabel()
    private var tokenizeButton = UIButton(configuration: .filled())
    private var payButton = UIButton(configuration: .tinted())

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
        statusLabel.text = "Creating a payment method session…"

        tokenizeButton.configuration?.title = "Tokenize"
        tokenizeButton.isEnabled = false
        tokenizeButton.addTarget(self, action: #selector(tokenize), for: .touchUpInside)

        payButton.configuration?.title = "Pay with this token (server)"
        payButton.isHidden = true
        payButton.addTarget(self, action: #selector(payWithToken), for: .touchUpInside)

        Task { await start() }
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

            let vault = json["vault"] as? [String: Any]
            guard let vaultDetails = vaultDetails(vault, sdkAuthorization: sdkAuthorization) else {
                stack.addArrangedSubview(statusLabel)
                statusLabel.text = "This demo runs on the Hyperswitch and VGS vaults; this profile uses \(vault?["type"] ?? "another")."
                return
            }

            // The SDK goes by `environment` (.production unless named), as the docs say; this demo's server
            // hands out a sandbox or a live key, so the demo names the environment that key belongs to.
            let environment: HyperswitchEnvironment = publishableKey.hasPrefix("pk_snd_") ? .sandbox : .production
            let hyperswitch = Hyperswitch(configuration: HyperswitchConfiguration(publishableKey: publishableKey, environment: environment))
            let session = hyperswitch.initPaymentMethodSession(
                configuration: PaymentMethodSessionConfiguration(vaultDetails: vaultDetails)
            )
            show(session.createCardForm())
        } catch {
            stack.addArrangedSubview(statusLabel)
            statusLabel.text = "Could not reach the demo server: \(error.localizedDescription)"
        }
    }

    /// The vault the session's profile uses, as the demo server read it from the session.
    private func vaultDetails(_ vault: [String: Any]?, sdkAuthorization: String) -> VaultDetails? {
        switch vault?["type"] as? String ?? "hyperswitch" {
        case "hyperswitch":
            return .hyperswitch(sdkAuthorization: sdkAuthorization)
        case "vgs":
            guard let vaultId = vault?["vaultId"] as? String, !vaultId.isEmpty else { return nil }
            return .vgs(
                vaultId: vaultId,
                environment: vault?["environment"] as? String,
                routeId: vault?["routeId"] as? String,
                cname: vault?["cname"] as? String
            )
        default:
            return nil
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
            payButton,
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
        /// A new save starts over: whatever card was saved before is no longer the one shown.
        savedToken = nil
        payButton.isHidden = true
        statusLabel.text = "Tokenizing…"
        Task {
            switch await form.tokenize() {
            case .success(let card):
                statusLabel.text = "Token: \(card.paymentMethodToken ?? card.tokens.description)"
                savedToken = card.paymentMethodToken
                payButton.isHidden = savedToken == nil
                payButton.isEnabled = savedToken != nil
            case .failure(let error):
                statusLabel.text = "Failed (\(error.code)): \(error.message)"
                tokenizeButton.isEnabled = true
            }
        }
    }

    /// The merchant's server's part: a payment confirmed with the saved card's token. Once per
    /// token, never retried: an answer lost on the way back may hide a payment that went through,
    /// and a second try would charge again. To pay again, save the card again.
    @objc private func payWithToken() {
        guard let token = savedToken else { return }
        savedToken = nil
        payButton.isEnabled = false
        statusLabel.text = "Paying with the token on the server…"
        Task {
            do {
                let json = try await NetworkUtility.postData(
                    to: "/confirm-with-token",
                    body: ["paymentToken": token],
                    baseUrl: backendUrl
                )
                let outcome = json["status"] as? String ?? ""
                let paymentId = json["paymentId"] as? String ?? ""
                if outcome == "succeeded" {
                    statusLabel.text = "Payment \(paymentId): succeeded"
                } else {
                    let error = [json["errorCode"] as? String, json["errorMessage"] as? String, json["error"] as? String]
                        .compactMap { $0 }
                        .joined(separator: ": ")
                    statusLabel.text = outcome.isEmpty
                        ? "Payment failed: \(error)"
                        : "Payment \(paymentId): \(outcome) \(error)"
                }
            } catch {
                statusLabel.text = "No answer from the server: the payment may have gone through. Not retried."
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
