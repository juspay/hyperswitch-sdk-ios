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
public final class CardForm {

    public struct Configuration {
        /// Above the session's appearance, below each field's own styles.
        public var appearance: Appearance?
        /// Opt every field out of the default styling. A field's own option wins.
        public var unstyled: Bool?
        /// How long a `tokenize()` made before the form is ready waits for it, in seconds. Default 10.
        public var readyTimeout: TimeInterval?

        public init(appearance: Appearance? = nil, unstyled: Bool? = nil, readyTimeout: TimeInterval? = nil) {
            self.appearance = appearance
            self.unstyled = unstyled
            self.readyTimeout = readyTimeout
        }
    }

    public enum Status { case initializing, ready, tokenizing, error }

    /// The fields can take input and `tokenize()` can run.
    public var onReady: (() -> Void)?
    public var onChange: ((CardFormState) -> Void)?
    /// The form cannot work: the session was refused, or its vault cannot be shown here. Also called
    /// when one of its fields could not be shown, with that field as `CardFormError.elementType`: the
    /// field shows nothing and takes no room, and the form keeps running.
    public var onError: ((CardFormError) -> Void)?

    /// The latest card-free snapshot, or nil before the first field has reported.
    public private(set) var state: CardFormState?

    public var isReady: Bool {
        if case .ready = phase { return true }
        return false
    }

    public var status: Status {
        if case .failed = phase { return .error }
        if tokenizing?.commandId != nil { return .tokenizing }
        if case .ready = phase { return .ready }
        return .initializing
    }

    internal let formId = UUID().uuidString

    private enum Phase {
        case opening
        case ready
        case failed(String)
    }

    private var phase = Phase.opening
    /// Commands reach the bundle only once it listens, which the form's first word proves.
    private var whenSettled: [() -> Void] = []

    /// The one tokenize in flight. Calls made while it runs join it and get its result. Before the
    /// form is ready it waits, with no command id, for up to `readyTimeout`.
    private final class Tokenizing {
        let providerData: String?
        var commandId: String?
        var completions: [(TokenizeResult) -> Void] = []
        var timeout: DispatchWorkItem?

        init(providerData: String?) {
            self.providerData = providerData
        }
    }

    private var tokenizing: Tokenizing?
    private let readyTimeout: TimeInterval
    /// What every field of this form starts from; a field's own options are laid over it.
    private let fieldDefaults: CardFieldOptions

    private let host: PaymentMethodsHost
    private var surface: HeadlessSurface?
    /// The fields made from this form, held weakly: once the form is released they show nothing,
    /// and it tells them to take no room.
    private let fields = NSHashTable<CardFieldView>.weakObjects()

    internal init(
        hyperswitchConfiguration: HyperswitchConfiguration,
        sessionConfiguration: PaymentMethodSessionConfiguration,
        configuration: Configuration,
        host: PaymentMethodsHost = .shared
    ) {
        self.host = host
        self.readyTimeout = configuration.readyTimeout ?? 10
        self.fieldDefaults = CardFieldOptions(unstyled: configuration.unstyled)

        var props: [String: Any] = [
            "type": PaymentMethodsProtocol.formType,
            "protocolVersion": PaymentMethodsProtocol.version,
            "formId": formId,
            "hyper": hyperswitchConfiguration.paymentMethodsProps,
            "vaultDetails": sessionConfiguration.vaultDetails.wire,
        ]
        let appearance = configuration.appearance?.over(sessionConfiguration.appearance) ?? sessionConfiguration.appearance
        if let appearance = appearance?.wire, !appearance.isEmpty { props["appearance"] = appearance }
        props["locale"] = sessionConfiguration.locale
        props["readyTimeoutMs"] = configuration.readyTimeout.map { $0 * 1000 }

        /// A root that never joins a window. Stopping it is what ends the form in the bundle.
        self.surface = HeadlessSurface(
            host: host,
            moduleName: PaymentMethodsProtocol.formComponent,
            initialProperties: ["props": props],
            owner: self
        )
        host.opened(self)
    }

    deinit {
        let surface = self.surface
        /// A tokenize still waiting (for the form to be ready, or for its answer) is answered:
        /// nothing else will answer it once the form is gone.
        let pending = self.tokenizing
        let fields = self.fields.allObjects
        let end = {
            surface?.stop()
            fields.forEach { $0.collapse() }
            pending?.timeout?.cancel()
            pending?.completions.forEach { $0(.failure(.local("form_unavailable", "The card form was released."))) }
        }
        if Thread.isMainThread {
            end()
        } else {
            DispatchQueue.main.async(execute: end)
        }
    }

    // MARK: Fields

    public func cardNumberField(_ options: CardFieldOptions = CardFieldOptions()) -> CardFieldView {
        field(.cardNumber, options)
    }

    public func cardExpiryField(_ options: CardFieldOptions = CardFieldOptions()) -> CardFieldView {
        field(.cardExpiry, options)
    }

    public func cardCvcField(_ options: CardFieldOptions = CardFieldOptions()) -> CardFieldView {
        field(.cardCvc, options)
    }

    public func cardholderNameField(_ options: CardFieldOptions = CardFieldOptions()) -> CardFieldView {
        field(.cardholderName, options)
    }

    private func field(_ elementType: CardElementType, _ options: CardFieldOptions) -> CardFieldView {
        let field = CardFieldView(form: self, host: host, elementType: elementType, options: options.over(fieldDefaults))
        fields.add(field)
        return field
    }

    // MARK: Tokenize

    /// Sends the card to the vault and returns its token. Never throws: a card that cannot
    /// be tokenized is a `.failure`, and the fields show why. `providerData` is passed to the
    /// vault's own tokenize call; the Hyperswitch vault needs none. It must hold only JSON values,
    /// or the call fails with `invalid_provider_data`.
    ///
    /// A call made while another is running joins it and gets its result: its own `providerData`
    /// is not used. With VGS, a second call with a different `routeId` gets the first call's
    /// result, so wait for one call to finish before making one that needs other provider data.
    public func tokenize(providerData: [String: Any]? = nil) async -> TokenizeResult {
        await withCheckedContinuation { continuation in
            onMain { self.tokenize(providerData: providerData) { continuation.resume(returning: $0) } }
        }
    }

    public func tokenize(providerData: [String: Any]? = nil, completion: @escaping (TokenizeResult) -> Void) {
        onMain {
            if case .failed(let message) = self.phase {
                completion(.failure(.local("form_unavailable", message)))
                return
            }
            /* Written out before anything waits on it: a value JSON cannot hold fails this call
               alone, rather than being dropped with the rest of providerData. */
            var providerJson: String?
            if let providerData {
                guard JSONSerialization.isValidJSONObject(providerData),
                    let data = try? JSONSerialization.data(withJSONObject: providerData)
                else {
                    completion(.failure(.local("invalid_provider_data", "providerData holds a value JSON cannot carry.")))
                    return
                }
                providerJson = String(data: data, encoding: .utf8)
            }
            /* Concurrent calls share one request and its result. */
            if let current = self.tokenizing {
                current.completions.append(completion)
                return
            }
            let next = Tokenizing(providerData: providerJson)
            next.completions.append(completion)
            self.tokenizing = next
            if case .ready = self.phase {
                self.start(next)
            } else {
                let timeout = DispatchWorkItem { [weak self, weak next] in
                    guard let self, let next, self.tokenizing === next, next.commandId == nil else { return }
                    self.finish(next, .failure(TokenizeError(kind: .api, code: "sdk_not_ready", message: "The card form was not ready in time.")))
                }
                next.timeout = timeout
                DispatchQueue.main.asyncAfter(deadline: .now() + self.readyTimeout, execute: timeout)
            }
        }
    }

    // MARK: Internal

    internal func send(fieldCommand name: String, for elementType: CardElementType) {
        onMain {
            /// Held until the form settles: weakly, so a form released while opening is not kept alive.
            self.whenFormSettles { [weak self] in
                guard let self, case .ready = self.phase else { return }
                self.send([
                    "commandId": UUID().uuidString,
                    "name": name,
                    "elementType": elementType.rawValue,
                ])
            }
        }
    }

    /// A field's options changed after it started. They go as a command, never as new root
    /// props: React Native logs every props update, release builds included, and the options can
    /// hold a saved card's token.
    internal func sendUpdate(_ options: CardFieldOptions, for elementType: CardElementType) {
        onMain {
            self.whenFormSettles { [weak self] in
                let props = options.props
                guard let self, case .ready = self.phase,
                    JSONSerialization.isValidJSONObject(props),
                    let data = try? JSONSerialization.data(withJSONObject: props),
                    let json = String(data: data, encoding: .utf8)
                else { return }
                self.send([
                    "commandId": UUID().uuidString,
                    "name": "update",
                    "elementType": elementType.rawValue,
                    "options": json,
                ])
            }
        }
    }

    private func start(_ next: Tokenizing) {
        next.timeout?.cancel()
        let commandId = UUID().uuidString
        next.commandId = commandId
        var command: [String: Any] = ["commandId": commandId, "name": "tokenize"]
        command["providerData"] = next.providerData
        /// No screen to send it to: answer now rather than wait for a reply that cannot come.
        if !send(command) {
            finish(next, .failure(.local("form_unavailable", "The card form is no longer running.")))
        }
    }

    private func finish(_ done: Tokenizing, _ result: TokenizeResult) {
        done.timeout?.cancel()
        if tokenizing === done { tokenizing = nil }
        done.completions.forEach { $0(result) }
    }

    @discardableResult
    private func send(_ command: [String: Any]) -> Bool {
        guard let rootTag = surface?.rootTag else { return false }
        var command = command
        command["rootTag"] = rootTag
        command["formId"] = formId
        /// False when the module has gone: the caller answers, or a tokenize would wait forever.
        return host.module.send(command: command)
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
        guard let pending = tokenizing else { return }
        switch next {
        case .ready:
            if pending.commandId == nil { start(pending) }
        case .failed(let message):
            finish(pending, .failure(.local("form_unavailable", message)))
        case .opening:
            break
        }
    }

    /// Ends a ready form whose screen has gone: its fields take no room and a tokenize still
    /// waiting is answered with `message`, as when the form is released.
    private func end(_ message: String) {
        phase = .failed(message)
        host.ended(self)
        surface?.stop()
        surface = nil
        fields.allObjects.forEach { $0.collapse() }
        fields.removeAllObjects()
        if let pending = tokenizing {
            finish(pending, .failure(.local("form_unavailable", message)))
        }
    }

    /// The host stopped under the form (a fatal JavaScript error, see PaymentMethodsHost): it ends as
    /// a released form does, and `onError` says why, unless it had already failed and said so.
    internal func hostStopped(_ message: String) {
        onMain {
            if case .failed = self.phase {
                self.end(message)
                return
            }
            if case .opening = self.phase { self.settle(.failed(message)) }
            self.end(message)
            self.onError?(CardFormError(message: message))
        }
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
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
            /// After ready, the bundle has already closed the form (its error boundary did), so
            /// it ends here as a released form does. Before, the form simply never opened.
            if case .ready = phase {
                end(message)
            } else {
                settle(.failed(message))
            }
            onError?(CardFormError(message: message))

        case PaymentMethodsProtocol.FormEvent.commandResult:
            guard let pending = tokenizing,
                let commandId = pending.commandId,
                commandId == payload["commandId"] as? String
            else { return }
            finish(pending, TokenizeResult(commandResult: payload))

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
        props["environment"] = environment.map { environment -> String in
            switch environment {
            case .production: return "PROD"
            case .sandbox: return "SANDBOX"
            case .integ: return "INTEG"
            }
        }
        props["customEndpoints"] = customEndpoints.flatMap { try? $0.toDictionary() }
        return props
    }
}
