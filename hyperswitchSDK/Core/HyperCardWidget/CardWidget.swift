//
//  CardWidget.swift
//  Hyperswitch
//
//  Created by Pradeep Kumar on 22/10/26.
//

import Foundation
import HyperswitchReactNative
import HyperswitchShared

/// The payments side of a card form that pays: hyperswitch-client-core's CardWidget, a React
/// root on the payments host that draws nothing. It opens the form's hosted form with the
/// payment's vault (through HyperVaultRelay), and on each confirm tokenizes it, confirms the
/// payment and runs 3DS.
///
/// Like a payment widget it is driven by a `widgetConfirm` attempt on its props and answers on
/// HyperModule's widget channels, which find it by its root tag. Its root never joins a window:
/// the bundle's SafeAreaProvider starts from the window's initial metrics, so nothing waits on
/// a measurement. Main thread.
internal final class CardWidget: CardFormRuntime {

    private static let componentName = "hyperSwitch"
    private static let widgetType = "card"
    private static let sessionClosedMessage = "The payment session was closed"

    /// The form owns this widget, so it is not kept here.
    private weak var form: PayingCardForm?
    /// The form keeps its session, so it is not kept here either. Each confirm reads the
    /// session's current payment from it: `updateIntent` can switch the session to another
    /// payment after this widget started, and the props it started with name the old one.
    private weak var session: PaymentSession?
    private let formId: String
    private var initialProperties: [String: Any]
    private var surface: HeadlessSurface?
    private var attempt = 0
    private var pending: ((PaymentResult) -> Void)?

    internal init(form: PayingCardForm, session: PaymentSession, locale: String?, netceteraSDKApiKey: String?) {
        self.form = form
        self.session = session
        self.formId = form.formId

        var cardForm: [String: Any] = ["formId": form.formId]
        cardForm["locale"] = locale
        /// The bundle reads the Netcetera key from the widget's configuration, as it does for a
        /// payment widget; without it a payment that needs native 3DS cannot run it.
        var configuration: [String: Any] = ["hideConfirmButton": true]
        configuration["netceteraSDKApiKey"] = netceteraSDKApiKey
        let props: [String: Any] = [
            "type": Self.widgetType,
            "from": "nativeWidget",
            "hyperswitchConfig": (try? session.hyperswitchConfiguration?.toDictionary()) as Any,
            "paymentSessionConfig": (try? session.paymentSessionConfiguration.toDictionary()) as Any,
            "sdkParams": session.sdkParams(),
            "configuration": configuration,
            "cardForm": cardForm,
        ]
        self.initialProperties = ["props": props]

        /// A closed session starts no surface again (as `getCustomerSavedPaymentMethods`): the
        /// form is refused, said once the app has had the chance to listen, and every confirm is
        /// refused with SESSION_CLOSED.
        guard !session.reactRuntime.closed else {
            DispatchQueue.main.async { [weak form] in
                form?.onWidgetError(message: Self.sessionClosedMessage)
            }
            return
        }
        self.surface = HeadlessSurface(
            host: RNViewManager.shared,
            moduleName: Self.componentName,
            initialProperties: initialProperties,
            owner: self
        )
        /// `close()` stops it with the session's other surfaces.
        session.reactRuntime.cardWidgets.add(self)
    }

    // MARK: CardFormRuntime

    internal func confirm(completion: @escaping (PaymentResult) -> Void) {
        guard pending == nil else {
            completion(Self.failed("confirm_in_progress", "A payment is already in progress for this card form."))
            return
        }
        /// After `close()` the bundle has forgotten the session, and the app said it is done with it.
        guard let session = session, !session.reactRuntime.closed else {
            completion(Self.failed("SESSION_CLOSED", Self.sessionClosedMessage))
            return
        }
        guard let surface = surface, var props = initialProperties["props"] as? [String: Any] else {
            completion(Self.failed("form_unavailable", "The card form was closed."))
            return
        }
        /// The session is between payments: the credentials this would confirm with are about to
        /// be replaced, so the confirm would pay the old payment (PaymentWidget refuses too).
        guard session.reactRuntime.updateIntentAttempt == nil else {
            completion(Self.failed("UPDATE_IN_PROGRESS", "An intent update is in progress; confirm after it completes"))
            return
        }
        pending = completion
        attempt += 1
        /// The bundle re-reads every prop on each update, so the confirm carries the session's
        /// current payment: resending the one this widget started with would switch it back.
        props["paymentSessionConfig"] = (try? session.paymentSessionConfiguration.toDictionary()) as Any
        props["sdkParams"] = session.sdkParams()
        props["widgetConfirm"] = ["attempt": attempt]
        initialProperties["props"] = props
        surface.updateProps(initialProperties)
    }

    /// A confirm still pending was handed to the bundle, which may already have confirmed the
    /// payment: it is answered as an unknown outcome, never as a form that did not pay, so the
    /// app checks the payment's status before it retries.
    /// The session was closed: the form's fields end too (PayingCardForm.sessionClosed), then
    /// the widget stops as in [stop].
    internal func closeForSession() {
        form?.sessionClosed()
        stop()
    }

    internal func stop() {
        surface?.stop()
        surface = nil
        if let pending = pending {
            self.pending = nil
            pending(Self.failed("unknown_outcome", "The payment's outcome is not known. Check its status before trying again."))
        }
    }

    // MARK: From the bundle

    /// The widget's confirm outcome (HyperModule.notifyWidgetPaymentResult). [answering] is the
    /// `widgetConfirm` attempt it answers, when the bundle names one: a late result of an earlier
    /// attempt (a 3DS flow that reports twice) is dropped rather than settling the current one. A
    /// result that names none (an older bundle, a `widget_not_ready` answer) settles as before.
    internal func onResult(_ result: PaymentResult, answering: Int?) {
        guard let pending = pending else { return }
        if let answering = answering, answering != attempt { return }
        self.pending = nil
        pending(result)
    }

    /// An event from the widget (HyperModule.emitPaymentEvent): only `error` concerns the form.
    internal func onEvent(type: String, payload: [String: Any]) {
        guard type == "error" else { return }
        form?.onWidgetError(message: payload["message"] as? String ?? "The card form cannot pay.")
    }

    /// HyperVaultRelay: open the form with the payment's vault.
    internal func openVaultForm(_ descriptorJson: String) {
        guard let data = descriptorJson.data(using: .utf8),
            let descriptor = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            descriptor["formId"] as? String == formId
        else { return }
        form?.openForm(descriptor: Self.withoutNulls(descriptor))
    }

    /// HyperVaultRelay: tokenize the form; [reply] gets its PM_COMMAND_RESULT payload as JSON.
    internal func tokenizeVaultForm(_ formId: String, reply: @escaping (String) -> Void) {
        guard formId == self.formId, let form = form else {
            reply(Self.refusal("No card form \"\(formId)\" belongs to this widget."))
            return
        }
        form.tokenizeForWidget(reply: reply)
    }

    /// A tokenize the relay could not run, in the shape of a PM_COMMAND_RESULT payload.
    internal static func refusal(_ message: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: ["ok": false, "message": message]),
            let json = String(data: data, encoding: .utf8)
        else { return "{\"ok\":false}" }
        return json
    }

    private static func failed(_ code: String, _ message: String) -> PaymentResult {
        .failed(error: NSError.hyperswitch(code, message))
    }

    /// An absent value stays absent in the form's props, as it would had native built them.
    private static func withoutNulls(_ dictionary: [String: Any]) -> [String: Any] {
        dictionary.reduce(into: [:]) { result, entry in
            switch entry.value {
            case is NSNull:
                break
            case let nested as [String: Any]:
                result[entry.key] = withoutNulls(nested)
            default:
                result[entry.key] = entry.value
            }
        }
    }
}
