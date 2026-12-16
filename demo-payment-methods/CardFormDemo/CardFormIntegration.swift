// The complete Hyperswitch Card Form integration, in one file and in the order of the guide
// "iOS with REST API Integration".
//
// To use it in your app: add the HyperswitchPaymentMethods product of the hyperswitch-sdk-ios-spm
// package (2.1), then copy this file. Your app gets `vault_details` from your own server, which
// creates the session with your secret API key (1). Decode it as `SessionVaultDetails` and then:
//
//     private let integration = CardFormIntegration()                       // keep a strong reference
//     integration.onChange = { [weak self] _ in ... }                       // enable your button
//     integration.showCardForm(vault: vaultDetails, in: stackView)          // 2.4 save a card
//     integration.tokenize(onSuccess: { ... }, onFailure: { ... })          // 3   get the token
//     integration.release()                                                 // clear the card

import HyperswitchPaymentMethods
import UIKit

// MARK: - 2.2 Initialize the SDK

/// Your keys, here from Config.xcconfig through Info.plist. The secret API key stays on your server.
enum HyperswitchKeys {
    static let publishableKey = value("HyperswitchPublishableKey")
    static let profileId = value("HyperswitchProfileId")

    private static func value(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }
}

private let config = HyperswitchConfiguration(
    publishableKey: HyperswitchKeys.publishableKey,
    profileId: HyperswitchKeys.profileId.isEmpty ? nil : HyperswitchKeys.profileId, // optional
    environment: .sandbox // .production (default) | .sandbox
)

// Created once, the first time a card form is shown.
private let hyperswitch = Hyperswitch(configuration: config)

// MARK: - 2.3 Session options

// The session's vault_details, decoded from your server's response
struct SessionVaultDetails: Decodable {
    let vaultType: String
    let vaultData: [String: String]

    enum CodingKeys: String, CodingKey {
        case vaultType = "vault_type"
        case vaultData = "vault_data"
    }
}

// Maps the session's vault_details to the SDK's VaultDetails (see "Vault providers")
func toVaultDetails(_ vault: SessionVaultDetails) -> VaultDetails {
    let data = vault.vaultData
    return vault.vaultType == "vgs"
        ? .vgs(vaultId: data["vault_id"] ?? "", environment: data["environment"])
        : .hyperswitch(sdkAuthorization: data["sdk_authorization"] ?? "")
}

func sessionConfiguration(for vault: SessionVaultDetails) -> PaymentMethodSessionConfiguration {
    PaymentMethodSessionConfiguration(
        vaultDetails: toVaultDetails(vault),
        appearance: .checkout, // see "Appearance" at the end of this file
        locale: "en"
    )
}

// MARK: - The card form

/// One card form at a time, for one screen. Use it from the main thread.
@MainActor
final class CardFormIntegration {

    // What your screen listens to. Capture your screen with [weak self].

    /// The form's state changed: enable your button with `canTokenize`.
    var onChange: ((CardFormState) -> Void)?
    /// The focused field, or nil.
    var onActiveField: ((CardFieldView?) -> Void)?
    /// The form itself failed. Create a new session and a new form.
    var onFormFailed: (() -> Void)?
    /// The name of every SDK event, for your logs. No event carries card data.
    var onEvent: ((String) -> Void)?

    // Keep a strong reference: you need the form to call tokenize().
    private var cardForm: CardForm?
    private var fields: [CardFieldView] = []
    private weak var activeField: CardFieldView?
    private var isTokenizing = false

    var status: CardForm.Status? { cardForm?.status }

    /// The fields are valid, the form is ready and no tokenize() is running.
    var canTokenize: Bool { !isTokenizing && cardForm?.status == .ready && cardForm?.state?.isValid == true }

    // MARK: 2.4 Save a card

    func showCardForm(vault: SessionVaultDetails, in stackView: UIStackView) {
        let session = hyperswitch.initPaymentMethodSession(configuration: sessionConfiguration(for: vault))
        let form = session.createCardForm()

        // Each field is a UIView: place it anywhere in your own layout.
        let number = CardFieldView(
            form: form,
            elementType: .cardNumber,
            options: CardFieldOptions(
                placeholder: "1234 5678 9012 3456",
                errorDisplay: .inline,
                styles: FieldStyles(input: InputStyle(font: .systemFont(ofSize: 16, weight: .medium)))
            )
        )
        let expiry = CardFieldView(form: form, elementType: .cardExpiry, options: CardFieldOptions(errorDisplay: .inline))
        let cvc = CardFieldView(form: form, elementType: .cardCvc, options: CardFieldOptions(errorDisplay: .inline))
        let name = CardFieldView(form: form, elementType: .cardholderName) // optional for the customer

        let expiryAndCvc = UIStackView(arrangedSubviews: [expiry, cvc])
        expiryAndCvc.distribution = .fillEqually
        expiryAndCvc.alignment = .top
        expiryAndCvc.spacing = 12
        stackView.addArrangedSubview(number)
        stackView.addArrangedSubview(expiryAndCvc)
        stackView.addArrangedSubview(name)

        keep(form, with: [number, expiry, cvc, name])
    }

    // MARK: 2.5 Re-collect CVC for a saved card

    /// `paymentMethodToken` and `cardNetwork` come from your server's saved-card list.
    func showCvcForm(
        vault: SessionVaultDetails, paymentMethodToken: String, cardNetwork: String?, in stackView: UIStackView
    ) {
        let session = hyperswitch.initPaymentMethodSession(configuration: sessionConfiguration(for: vault))
        let cvcForm = session.createCardForm()
        // The CVC field must be the only field in the form.
        let cvcField = CardFieldView(
            form: cvcForm,
            elementType: .cardCvc,
            options: cvcOptions(paymentMethodToken: paymentMethodToken, cardNetwork: cardNetwork)
        )
        stackView.addArrangedSubview(cvcField)

        keep(cvcForm, with: [cvcField])
    }

    /// The customer selected a different saved card: the field updates in place.
    func updateCvcField(paymentMethodToken: String, cardNetwork: String?) {
        guard let cvcField = fields.first else { return }
        cvcField.clear() // the CVC typed so far belongs to the other card
        cvcField.update(cvcOptions(paymentMethodToken: paymentMethodToken, cardNetwork: cardNetwork))
    }

    private func cvcOptions(paymentMethodToken: String, cardNetwork: String?) -> CardFieldOptions {
        CardFieldOptions(
            errorDisplay: .inline,
            savedCard: SavedCard(
                paymentMethodToken: paymentMethodToken, // payment_method_token
                cardNetwork: cardNetwork                // payment_method_data.card.card_network
            )
        )
    }

    // MARK: Events of the form and its fields

    private func keep(_ form: CardForm, with fields: [CardFieldView]) {
        cardForm = form
        self.fields = fields
        fields.forEach(listen)

        // [weak self] in every callback: this object owns the form, so a strong one would be a cycle.
        form.onReady = { [weak self] in self?.onEvent?("form.onReady") }
        form.onChange = { [weak self] state in
            self?.onEvent?("form.onChange isValid: \(state.isValid)")
            self?.onChange?(state)
        }
        form.onError = { [weak self] error in
            self?.onEvent?("form.onError \(error.message)")
            // With an elementType only that field failed, and the form keeps running.
            if error.elementType == nil { self?.onFormFailed?() }
        }
    }

    // Do not use the field inside its own callbacks without [weak field]: the field, its form and
    // the card would then never be released.
    private func listen(to field: CardFieldView) {
        let type = field.elementType
        field.onReady = { [weak self] in self?.onEvent?("\(type).onReady") }
        field.onFocus = { [weak self, weak field] in
            self?.onEvent?("\(type).onFocus")
            self?.setActiveField(field)
        }
        field.onBlur = { [weak self] in
            self?.onEvent?("\(type).onBlur")
            if self?.activeField?.elementType == type { self?.setActiveField(nil) }
        }
        field.onChange = { [weak self] state in self?.onEvent?("\(type).onChange isValid: \(state.isValid)") }
    }

    private func setActiveField(_ field: CardFieldView?) {
        activeField = field
        onActiveField?(field)
    }

    // MARK: 3. Tokenize, and handle results and errors

    /// Call it when the customer taps your button. One tokenize() runs at a time: a call made while
    /// one is running is ignored.
    func tokenize(onSuccess: @escaping (TokenizedCard) -> Void, onFailure: @escaping (TokenizeError) -> Void) {
        guard let form = cardForm, !isTokenizing else { return }
        isTokenizing = true
        Task {
            let result = await form.tokenize()
            guard form === cardForm else { return } // released in the meantime
            isTokenizing = false
            switch result {
            case .success(let card):
                // card.tokens: the vault's tokens; send to your server
                // card.card: bin, last4, brand, expiry when reported by the vault
                // card.savedCard: the saved card passed in options (2.5)
                onSuccess(card)
            case .failure(let error):
                // error.kind, error.code, error.message
                // When error.needsNewSession is true, get a new session from your server first.
                onFailure(error)
            }
        }
    }

    /// Call it after a success, and before a new form. A field keeps its form alive: the card is
    /// cleared when both the form and its fields are released.
    func release() {
        fields.forEach { $0.removeFromSuperview() }
        fields = []
        cardForm = nil
        isTokenizing = false
    }
}

extension TokenizeError {
    /// Whether this form cannot be used again. If so, get a new session and show a new form.
    /// Otherwise the customer can correct the fields, or just try again.
    var needsNewSession: Bool {
        switch code {
        case "form_unavailable": return true
        case "sdk_not_ready": return false
        // .api: tokenization_failed, invalid_session, session_consumed, and unknown_outcome, where the
        // card may have been saved: check the saved cards first
        default: return kind == .api
        }
    }
}

// MARK: - Appearance

extension CardForm.Appearance {
    /// Shared by every field. The colors are dynamic, so they follow light and dark mode.
    static var checkout: CardForm.Appearance {
        var appearance = CardForm.Appearance()
        appearance.colors.primary = .systemBlue
        appearance.colors.componentBackground = .secondarySystemBackground
        appearance.colors.componentBorder = .separator
        appearance.colors.componentText = .label
        appearance.colors.placeholderText = .secondaryLabel
        appearance.shapes.borderRadius = 8
        appearance.shapes.inputHeight = 44
        appearance.labels = .floating
        return appearance
    }
}
