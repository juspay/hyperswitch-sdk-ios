//
//  PaymentMethodSession.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 21/09/26.
//

import Foundation
import HyperswitchShared

public struct PaymentMethodSessionConfiguration {

    public init(
        vaultDetails: VaultDetails,
        appearance: CardForm.Appearance = CardForm.Appearance(),
        locale: String? = nil
    ) {
        self.vaultDetails = vaultDetails
        self.appearance = appearance
        self.locale = locale
    }

    /// The vault that stores the card, from the `vault_details` of your server's payment method session
    public var vaultDetails: VaultDetails

    /// Describes the appearance of the fields of every form of this session. A form's own
    /// appearance overrides it.
    public var appearance: CardForm.Appearance

    /// Locale override for field labels and error messages (e.g. "en", "fr").
    public var locale: String?
}

/// A payment method session: the place card forms come from.
public final class PaymentMethodSession {

    private let hyperswitchConfiguration: HyperswitchConfiguration
    private let configuration: PaymentMethodSessionConfiguration

    internal init(hyperswitchConfiguration: HyperswitchConfiguration, configuration: PaymentMethodSessionConfiguration) {
        self.hyperswitchConfiguration = hyperswitchConfiguration
        self.configuration = configuration
    }

    public func createCardForm(configuration: CardForm.Configuration = CardForm.Configuration()) -> CardForm {
        CardForm(
            hyperswitchConfiguration: hyperswitchConfiguration,
            sessionConfiguration: self.configuration,
            configuration: configuration
        )
    }
}

extension Hyperswitch {

    /// Starts the Payment Methods engine loading, so the first form does not wait for it.
    public func initPaymentMethodSession(configuration: PaymentMethodSessionConfiguration) -> PaymentMethodSession {
        PaymentMethodsHost.shared.warmUp()
        return PaymentMethodSession(hyperswitchConfiguration: hyperswitchConfiguration, configuration: configuration)
    }
}
