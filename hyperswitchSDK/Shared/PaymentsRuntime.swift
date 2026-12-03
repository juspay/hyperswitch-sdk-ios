//
//  PaymentsRuntime.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 26/09/26.
//

import Foundation

package protocol PaymentsRuntimeEntry: AnyObject {
    /// Boots the payments React host ahead of the first payment session.
    static func warmUp(configuration: HyperswitchConfiguration)
    /// Starts [session] on the payments React host; returns once its surfaces run.
    static func activate(_ session: PaymentSession) async
    /// Starts the payments side of [form], a card form that pays for [session]'s payment.
    /// [netceteraSDKApiKey] lets a payment that needs native 3DS run it (Netcetera).
    static func startCardWidget(
        for form: PayingCardForm,
        session: PaymentSession,
        locale: String?,
        netceteraSDKApiKey: String?
    ) -> CardFormRuntime
}

/// The payments SDK's side of a session it runs (`PaymentSession.runtime`).
package protocol PaymentSessionRuntime: AnyObject {
    /// `updateIntent` for [session]: its surfaces refetch with the new authorization first.
    func updateIntent(
        of session: PaymentSession,
        authorizationProvider: @escaping (@escaping (String) -> Void) -> Void,
        completion: @escaping (UpdateIntentResult) -> Void
    )
}

/// A card form that pays, as its payments side sees it. The form lives in the Payment Methods
/// SDK and its hosted form runs on that SDK's React host, which only the form can reach.
/// Main thread.
package protocol PayingCardForm: AnyObject {
    var formId: String { get }
    /// Opens the hosted form with this descriptor (the payment's vault), or replaces it.
    func openForm(descriptor: [String: Any])
    /// Sends the hosted form its `tokenize` command. [reply] gets the bundle's
    /// PM_COMMAND_RESULT payload as JSON, unread.
    func tokenizeForWidget(reply: @escaping (String) -> Void)
    /// The payments side cannot pay with this form; the form says why.
    func onWidgetError(message: String)
    /// The payment session the form pays for was closed: the hosted form ends with it, so its
    /// fields blank and it is no longer ready.
    func sessionClosed()
}

/// The payments SDK's side of a card form that pays (`CardForm`'s widget). Main thread.
package protocol CardFormRuntime: AnyObject {
    /// Pays once: a second confirm while one runs is refused at once.
    func confirm(completion: @escaping (PaymentResult) -> Void)
    /// Ends the payments side; a payment still pending is answered as not knowing its outcome.
    func stop()
}

package enum PaymentsRuntime {
    /// The payments SDK's entry point, or nil when the app does not link it.
    package static var entry: PaymentsRuntimeEntry.Type? {
        NSClassFromString("HyperswitchPaymentsRuntime") as? PaymentsRuntimeEntry.Type
    }
}
