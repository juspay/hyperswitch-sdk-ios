//
//  PaymentMethodSession.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 21/09/26.
//

import Foundation
import HyperswitchShared

/// What a payment method session needs. `vaultDetails` comes from the `vault_details` your
/// server's payment method session returned.
public struct PaymentMethodSessionConfiguration {
    public var vaultDetails: VaultDetails
    /// The lowest appearance layer of every form of this session.
    public var appearance: Appearance?
    /// The language of field labels and error messages, such as `en` or `fr`.
    public var locale: String?

    public init(vaultDetails: VaultDetails, appearance: Appearance? = nil, locale: String? = nil) {
        self.vaultDetails = vaultDetails
        self.appearance = appearance
        self.locale = locale
    }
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
