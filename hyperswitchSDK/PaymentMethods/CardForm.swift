//
//  CardForm.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 21/09/26.
//

import Foundation
import HyperswitchReactNative
import HyperswitchShared
import UIKit

/// One card form. It hands out its fields as views to place anywhere; they are one form
/// because this object made them, with nothing to link or register. The card lives as long
/// as this object does: releasing it clears the card. Use from the main thread.
///
/// A form from a payment method session saves the card with `tokenize()`; a form from
/// `PaymentSession.createCardForm()` pays with it, with `confirmPayment()`.
public final class CardForm {

    public struct Configuration {
        public var locale: String?
        /// A form that pays only: the API key of the Netcetera SDK, which runs 3DS in the app
        /// when the payment needs it (as `PaymentSheet.Configuration.netceteraSDKApiKey`).
        public var netceteraSDKApiKey: String?

        /// The released initializer, unchanged, so apps built against it keep working.
        public init(locale: String? = nil) {
            self.locale = locale
        }

        public init(locale: String? = nil, netceteraSDKApiKey: String?) {
            self.locale = locale
            self.netceteraSDKApiKey = netceteraSDKApiKey
        }
    }

    internal enum Purpose {
        /// Saves a card: the form opens on the payment method session.
        case save(HyperswitchConfiguration, PaymentMethodSessionConfiguration)
        /// Pays: the payment's CardWidget opens the form with the payment's vault.
        case pay(PaymentSession)
    }

    /// The fields can take input; `tokenize()` or `confirmPayment()` can run.
    public var onReady: (() -> Void)?
    public var onChange: ((CardFormState) -> Void)?
    /// The form cannot work: the session was refused, or its vault cannot be shown here.
    public var onError: ((CardFormError) -> Void)?

    /// The latest card-free snapshot, or nil before the first field has reported.
    public private(set) var state: CardFormState?

    public var isReady: Bool {
        if case .ready = phase { return true }
        return false
    }

    package let formId = UUID().uuidString

    private enum Phase {
        case opening
        case ready
        case failed(String)
    }

    private var phase = Phase.opening
    /// Commands reach the bundle only once it listens, which the form's first word proves.
    private var whenSettled: [() -> Void] = []
    private var pendingTokenize: PendingTokenize?

    private struct PendingTokenize {
        let commandId: String
        /// For a tokenize whose form went away before it answered (`openForm`).
        let onRefused: (_ code: String, _ message: String) -> Void
        let onResult: ([String: Any]) -> Void
    }

    private let purpose: Purpose
    private let host: PaymentMethodsHost
    private var surface: HeadlessSurface?

    /// The payments side of a form that pays; nil for a form that saves.
    private var widget: CardFormRuntime?

    internal init(
        purpose: Purpose,
        configuration: Configuration,
        host: PaymentMethodsHost = .shared
    ) {
        self.purpose = purpose
        self.host = host

        switch purpose {
        case .save(let hyperswitchConfiguration, let sessionConfiguration):
            var props: [String: Any] = [
                "type": PaymentMethodsProtocol.formType,
                "protocolVersion": PaymentMethodsProtocol.version,
                "formId": formId,
                "hyper": hyperswitchConfiguration.paymentMethodsProps,
                "sdkAuthorization": sessionConfiguration.sdkAuthorization,
            ]
            props["locale"] = configuration.locale
            self.surface = startForm(props)

        /// The form opens once the widget knows the payment's vault (`openForm`).
        case .pay(let session):
            host.warmUp()
            if let payments = PaymentsRuntime.entry {
                self.widget = payments.startCardWidget(
                    for: self,
                    session: session,
                    locale: configuration.locale,
                    netceteraSDKApiKey: configuration.netceteraSDKApiKey
                )
            } else {
                let message = "Paying with a card form needs the Hyperswitch payments SDK in the app."
                settle(.failed(message))
                /// Said once the app has had the chance to listen.
                DispatchQueue.main.async { [weak self] in self?.onError?(CardFormError(message: message)) }
            }
        }
    }

    deinit {
        let surface = self.surface
        let widget = self.widget
        if Thread.isMainThread {
            widget?.stop()
            surface?.stop()
        } else {
            DispatchQueue.main.async {
                widget?.stop()
                surface?.stop()
            }
        }
    }

    // MARK: Fields

    public func cardNumberField(_ options: CardFieldOptions = CardFieldOptions()) -> CardFieldView {
        CardFieldView(form: self, host: host, elementType: .cardNumber, options: options)
    }

    public func cardExpiryField(_ options: CardFieldOptions = CardFieldOptions()) -> CardFieldView {
        CardFieldView(form: self, host: host, elementType: .cardExpiry, options: options)
    }

    public func cardCvcField(_ options: CardFieldOptions = CardFieldOptions()) -> CardFieldView {
        CardFieldView(form: self, host: host, elementType: .cardCvc, options: options)
    }

    public func cardholderNameField(_ options: CardFieldOptions = CardFieldOptions()) -> CardFieldView {
        CardFieldView(form: self, host: host, elementType: .cardholderName, options: options)
    }

    // MARK: Tokenize

    /// Sends the card to the vault and returns its token. Never throws: a card that cannot
    /// be tokenized is a `.failure`, and the fields show why.
    public func tokenize() async -> TokenizeResult {
        await withCheckedContinuation { continuation in
            onMain { self.tokenize { continuation.resume(returning: $0) } }
        }
    }

    public func tokenize(completion: @escaping (TokenizeResult) -> Void) {
        onMain {
            if case .pay = self.purpose {
                completion(
                    .failure(
                        .local(
                            "unsupported_on_surface",
                            "tokenize() is not available on the payments surface — use confirmPayment()"
                        )
                    )
                )
                return
            }
            self.command(
                onRefused: { code, message in completion(.failure(.local(code, message))) },
                onResult: { payload in completion(TokenizeResult(commandResult: payload)) }
            )
        }
    }

    // MARK: Confirm

    /// Pays with the card: the vault tokenizes it, the payment is confirmed with the token and
    /// 3DS runs if the payment needs it. Never throws: a payment that does not complete is a
    /// `.failed` whose error's domain is its code.
    public func confirmPayment() async -> PaymentResult {
        await withCheckedContinuation { continuation in
            confirmPayment { continuation.resume(returning: $0) }
        }
    }

    public func confirmPayment(completion: @escaping (PaymentResult) -> Void) {
        onMain {
            guard case .pay = self.purpose else {
                completion(
                    Self.failed(
                        "unsupported_on_surface",
                        "confirmPayment() is not available on the vault surface — use tokenize()"
                    )
                )
                return
            }
            guard let widget = self.widget else {
                var message = "The card form was closed."
                if case .failed(let reason) = self.phase { message = reason }
                completion(Self.failed("form_unavailable", message))
                return
            }
            widget.confirm(completion: completion)
        }
    }

    // MARK: Internal

    internal func send(fieldCommand name: String, for elementType: CardElementType) {
        onMain {
            self.whenFormSettles {
                guard case .ready = self.phase else { return }
                self.send([
                    "commandId": UUID().uuidString,
                    "name": name,
                    "elementType": elementType.rawValue,
                ])
            }
        }
    }

    private func startForm(_ props: [String: Any]) -> HeadlessSurface {
        /// A root that never joins a window. Stopping it is what ends the form in the bundle.
        HeadlessSurface(
            host: host,
            moduleName: PaymentMethodsProtocol.formComponent,
            initialProperties: ["props": props],
            owner: self
        )
    }

    /// Runs the form's `tokenize` command once the form has settled; one at a time.
    private func command(
        onRefused: @escaping (_ code: String, _ message: String) -> Void,
        onResult: @escaping ([String: Any]) -> Void
    ) {
        whenFormSettles {
            if case .failed(let message) = self.phase {
                onRefused("form_unavailable", message)
                return
            }
            guard self.pendingTokenize == nil else {
                onRefused("tokenize_in_progress", "This form is already tokenizing.")
                return
            }
            let commandId = UUID().uuidString
            self.pendingTokenize = PendingTokenize(commandId: commandId, onRefused: onRefused, onResult: onResult)
            self.send(["commandId": commandId, "name": "tokenize"])
        }
    }

    private func send(_ command: [String: Any]) {
        guard let rootTag = surface?.rootTag else { return }
        var command = command
        command["rootTag"] = rootTag
        command["formId"] = formId
        host.module.send(command: command)
    }

    private func whenFormSettles(_ work: @escaping () -> Void) {
        if case .opening = phase {
            whenSettled.append(work)
        } else {
            work()
        }
    }

    private func settle(_ next: Phase) {
        guard case .opening = phase else { return }
        phase = next
        let waiting = whenSettled
        whenSettled = []
        waiting.forEach { $0() }
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    private static func failed(_ code: String, _ message: String) -> PaymentResult {
        .failed(error: NSError.hyperswitch(code, message))
    }

    private static func json(_ object: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(object),
            let data = try? JSONSerialization.data(withJSONObject: object),
            let json = String(data: data, encoding: .utf8)
        else { return "{\"ok\":false}" }
        return json
    }
}

extension CardForm: PayingCardForm {

    /// The widget has the payment's vault: open the form with it, or replace the form.
    package func openForm(descriptor: [String: Any]) {
        onMain {
            /// A tokenize the old form was running can no longer answer: it fails now, or the
            /// widget's confirm would wait on it for ever and refuse every confirm after it.
            if let pending = self.pendingTokenize {
                self.pendingTokenize = nil
                pending.onRefused("form_unavailable", "The card form was reopened before it finished tokenizing.")
            }
            self.surface?.stop()
            self.phase = .opening
            self.surface = self.startForm(descriptor)
        }
    }

    /// The widget's tokenize: [reply] gets the bundle's PM_COMMAND_RESULT payload as JSON, unread.
    package func tokenizeForWidget(reply: @escaping (String) -> Void) {
        onMain {
            self.command(
                onRefused: { _, message in reply(Self.json(["ok": false, "message": message])) },
                onResult: { payload in reply(Self.json(payload)) }
            )
        }
    }

    /// The session this form pays for was closed (PaymentSession.close()). The hosted form ends
    /// with it: its fields blank, so the card the payer typed is gone, a tokenize it was running
    /// is refused, and the form is no longer ready. Its confirms are refused by the widget.
    package func sessionClosed() {
        onMain {
            let message = "The payment session was closed"
            if let pending = self.pendingTokenize {
                self.pendingTokenize = nil
                pending.onRefused("SESSION_CLOSED", message)
            }
            self.surface?.stop()
            self.surface = nil
            if case .opening = self.phase {
                self.settle(.failed(message))
            } else {
                self.phase = .failed(message)
            }
        }
    }

    /// The widget cannot pay with this form; the form says why.
    package func onWidgetError(message: String) {
        settle(.failed(message))
        onError?(CardFormError(message: message))
    }
}

extension CardForm: PaymentMethodsEventTarget {

    internal func paymentMethodsEvent(_ name: String, payload: [String: Any]) {
        switch name {
        case PaymentMethodsProtocol.FormEvent.ready:
            settle(.ready)
            onReady?()

        case PaymentMethodsProtocol.FormEvent.change:
            let next = CardFormState(payload)
            guard next != state else { return }
            state = next
            onChange?(next)

        case PaymentMethodsProtocol.FormEvent.error:
            let message = payload["message"] as? String ?? "The card form could not be shown."
            settle(.failed(message))
            onError?(CardFormError(message: message))

        case PaymentMethodsProtocol.FormEvent.commandResult:
            guard let pending = pendingTokenize,
                pending.commandId == payload["commandId"] as? String
            else { return }
            pendingTokenize = nil
            pending.onResult(payload)

        default:
            break
        }
    }
}

extension HyperswitchConfiguration {
    /// As the bundle's `HyperswitchConfiguration` spells it.
    fileprivate var paymentMethodsProps: [String: Any] {
        var props: [String: Any] = ["publishableKey": publishableKey]
        props["profileId"] = profileId
        props["environment"] = environment.map { $0 == .production ? "PROD" : "SANDBOX" }
        props["customEndpoints"] = customEndpoints.flatMap { try? $0.toDictionary() }
        return props
    }
}
