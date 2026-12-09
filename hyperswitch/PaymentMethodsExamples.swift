//
//  PaymentMethodsExamples.swift
//  HyperswitchDemo
//
//  The Swift samples of the iOS Payment Methods SDK pages ("REST API integration" and
//  "Customization"), copied as written, with only the scaffolding they assume around them
//  (`hyperswitch`, `stackView`, `saveButton`, `showError`, a saved-card `entry`). If this file
//  stops compiling, the SDK and its documentation have drifted apart. Not shown anywhere.
//

import HyperswitchPaymentMethods
import UIKit

// Section 2.2
private func docsConfiguration() -> Hyperswitch {
    let config = HyperswitchConfiguration(
        publishableKey: "YOUR_PUBLISHABLE_KEY",
        profileId: "YOUR_PROFILE_ID", // optional; defaults to the profile in sdkAuthorization
        environment: .sandbox         // .production (default) | .sandbox | .integ
    )
    let hyperswitch = Hyperswitch(configuration: config)
    return hyperswitch
}

// Section 2.4: the session's vault_details, decoded from your server's response
private struct SessionVaultDetails: Decodable {
    let vaultType: String
    let vaultData: [String: String]

    enum CodingKeys: String, CodingKey {
        case vaultType = "vault_type"
        case vaultData = "vault_data"
    }
}

// Maps the session's vault_details to the SDK's VaultDetails (see "Vault providers")
private func toVaultDetails(_ vault: SessionVaultDetails) -> VaultDetails {
    let data = vault.vaultData
    return vault.vaultType == "vgs"
        ? .vgs(vaultId: data["vault_id"] ?? "", environment: data["environment"])
        : .hyperswitch(sdkAuthorization: data["sdk_authorization"] ?? "")
}

private struct SavedCardEntry {
    let paymentMethodToken: String
    let cardNetwork: String?
}

private final class DocsSaveCardViewController: UIViewController {

    private let hyperswitch = docsConfiguration()
    private let stackView = UIStackView()
    private let saveButton = UIButton()
    private func showError(_ message: String) {}
    private func sendTokenToServer(_ token: String?) {}
    private func setActiveField(_ type: CardElementType?) {}
    private func setValid(_ valid: Bool) {}

    // Keep a strong reference: releasing the form clears the card.
    private var cardForm: CardForm?

    // vaultDetails = toVaultDetails(vault_details from your server)
    func showCardForm(vaultDetails: VaultDetails) {
        let sessionConfig = PaymentMethodSessionConfiguration(
            vaultDetails: vaultDetails
        )
        let session = hyperswitch.initPaymentMethodSession(configuration: sessionConfig)

        let form = session.createCardForm()
        cardForm = form

        // Each field is a UIView: place it anywhere in your own layout.
        stackView.addArrangedSubview(form.cardNumberField())
        stackView.addArrangedSubview(form.cardExpiryField())
        stackView.addArrangedSubview(form.cardCvcField())
        stackView.addArrangedSubview(form.cardholderNameField())

        form.onChange = { [weak self] state in
            self?.saveButton.isEnabled = state.isComplete && state.isValid
        }
        form.onError = { [weak self] error in
            self?.showError(error.message)
        }
    }

    @objc func saveTapped() {
        guard let form = cardForm else { return }
        Task {
            switch await form.tokenize() {
            case .success(let card):
                // card.tokens: the vault's tokens; send to your server
                // card.card: bin, last4, brand, expiry when reported by the vault
                sendTokenToServer(card.paymentMethodToken)
            case .failure(let error):
                // error.kind, error.code, error.message
                showError(error.message)
            }
        }
    }

    // Section 2.5
    private func collectCvc(session: PaymentMethodSession, entry: SavedCardEntry) async {
        // session: a PaymentMethodSession, created as in section 2.4
        // entry: a saved card from your server's saved-card list (section 1)
        let cvcForm = session.createCardForm()
        let cvcField = cvcForm.cardCvcField(
            CardFieldOptions(
                savedCard: SavedCard(
                    paymentMethodToken: entry.paymentMethodToken, // payment_method_token
                    cardNetwork: entry.cardNetwork                // payment_method_data.card.card_network
                )
            )
        )
        stackView.addArrangedSubview(cvcField)

        if case .success(let card) = await cvcForm.tokenize() {
            // card.tokens    — the vault's tokens for the CVC
            // card.savedCard — the saved card passed in options
            _ = (card.tokens, card.savedCard, card.raw)
        }

        // API reference: CardFieldView.update(_:)
        cvcField.update(CardFieldOptions(savedCard: SavedCard(paymentMethodToken: entry.paymentMethodToken)))
    }

    // Appearance
    private func appearance(vaultDetails: VaultDetails, form: CardForm) {
        let appearance = Appearance(
            variables: Appearance.Variables(
                colorPrimary: .systemBlue,
                colorText: .label,
                borderRadius: 8,
                inputFieldHeight: 44
            ),
            labels: .floating,
            fields: [.cardCvc: FieldStyles(container: ContainerStyle(borderColor: .systemGray4))]
        )
        let sessionConfig = PaymentMethodSessionConfiguration(vaultDetails: vaultDetails, appearance: appearance)
        _ = sessionConfig

        let number = form.cardNumberField(
            CardFieldOptions(
                placeholder: "1234 5678 9012 3456",
                styles: FieldStyles(
                    container: ContainerStyle(borderColor: .systemGray4, borderWidth: 1, borderRadius: 8),
                    input: InputStyle(textColor: .label, font: .systemFont(ofSize: 16))
                )
            )
        )
        _ = number
    }

    // API reference: the members it lists, each used once.
    private func reference(session: PaymentMethodSession) async {
        let form = session.createCardForm(
            configuration: CardForm.Configuration(appearance: Appearance(), unstyled: false, readyTimeout: 5)
        )
        let status: CardForm.Status = form.status
        let ready: Bool = form.isReady
        _ = (status, ready, form.state)
        let result: TokenizeResult = await form.tokenize(providerData: ["routeId": "r_1"])
        _ = result
        _ = PaymentMethodSessionConfiguration(
            vaultDetails: .vgs(vaultId: "tnt", environment: "sandbox", routeId: "r", cname: "c"),
            locale: "fr"
        )
        _ = PaymentMethodSessionConfiguration(vaultDetails: .hyperswitch(sdkAuthorization: "x", environment: .sandbox))
        _ = CardFieldOptions(cvcIcon: .hidden, cardBrandIcon: .animated)
        _ = CardFieldOptions(labelBehavior: .above, errorDisplay: .colorOnly, cardBrandIcon: .hideGeneric)
    }

    // Customization: field and form events
    private func events(form: CardForm) {
        let number = form.cardNumberField()
        number.onReady = { /* number.elementType == .cardNumber */ }
        number.onFocus = { [weak self] in self?.setActiveField(number.elementType) }
        number.onBlur = { [weak self] in self?.setActiveField(nil) }
        number.onChange = { [weak self] state in self?.setValid(state.isValid) }
        // state: CardFieldState(elementType, isEmpty, isComplete, isValid, isTouched, brand, error)
        number.focus(); number.blur(); number.clear()
        _ = number.state

        form.onReady = { /* the fields accept input and tokenize() can run */ }
        form.onChange = { [weak self] state in
            self?.saveButton.isEnabled = state.isComplete && state.isValid
            // state.card   — card details, see below
            // state.fields — latest CardFieldState for each field on screen, by CardElementType
            _ = (state.card.formattedExpiry, state.card.isCardNumberComplete, state.card.isCvcComplete,
                 state.card.isExpiryComplete, state.card.isCardNumberValid, state.card.isExpiryValid, state.fields)
        }
    }
}
