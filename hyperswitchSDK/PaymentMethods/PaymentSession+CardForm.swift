//
//  PaymentSession+CardForm.swift
//  Hyperswitch
//
//  Created by Pradeep Kumar on 22/10/26.
//

import Foundation
import HyperswitchShared

extension PaymentSession {

    /// A card form that pays for this session's payment: place its fields anywhere, then call
    /// `CardForm.confirmPayment()`. It is the card form a payment method session makes, which
    /// saves a card instead. Paying needs the Hyperswitch payments SDK in the app too.
    ///
    /// `close()` ends the session's forms too: any form of a closed session fails
    /// `confirmPayment()` with SESSION_CLOSED, and one made after `close()` reports `onError`.
    public func createCardForm(configuration: CardForm.Configuration = CardForm.Configuration()) -> CardForm {
        CardForm(purpose: .pay(self), configuration: configuration)
    }
}
