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

    /// The form owns this widget, so it is not kept here.
    private weak var form: PayingCardForm?
    private let formId: String
    private var initialProperties: [String: Any]
    private var surface: HeadlessSurface?
    private var attempt = 0
    private var pending: ((PaymentResult) -> Void)?

    internal init(form: PayingCardForm, session: PaymentSession, locale: String?) {
        self.form = form
        self.formId = form.formId

        var cardForm: [String: Any] = ["formId": form.formId]
        cardForm["locale"] = locale
        let props: [String: Any] = [
            "type": Self.widgetType,
            "from": "nativeWidget",
            "hyperswitchConfig": (try? session.hyperswitchConfiguration?.toDictionary()) as Any,
            "paymentSessionConfig": (try? session.paymentSessionConfiguration.toDictionary()) as Any,
            "sdkParams": session.sdkParams(),
            "configuration": ["hideConfirmButton": true],
            "cardForm": cardForm,
        ]
        self.initialProperties = ["props": props]
        self.surface = HeadlessSurface(
            host: RNViewManager.shared,
            moduleName: Self.componentName,
            initialProperties: initialProperties,
            owner: self
        )
    }

    // MARK: CardFormRuntime

    internal func confirm(completion: @escaping (PaymentResult) -> Void) {
        guard pending == nil else {
            completion(Self.failed("confirm_in_progress", "A payment is already in progress for this card form."))
            return
        }
        guard let surface = surface, var props = initialProperties["props"] as? [String: Any] else {
            completion(Self.failed("form_unavailable", "The card form was closed."))
            return
        }
        pending = completion
        attempt += 1
        props["widgetConfirm"] = ["attempt": attempt]
        initialProperties["props"] = props
        surface.updateProps(initialProperties)
    }

    internal func stop() {
        surface?.stop()
        surface = nil
        if let pending = pending {
            self.pending = nil
            pending(
                Self.failed(
                    "form_unavailable",
                    "The card form was closed while a payment was in progress; check the payment's status."
                )
            )
        }
    }

    // MARK: From the bundle

    /// The widget's confirm outcome (HyperModule.notifyWidgetPaymentResult).
    internal func onResult(_ result: PaymentResult) {
        guard let pending = pending else { return }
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
