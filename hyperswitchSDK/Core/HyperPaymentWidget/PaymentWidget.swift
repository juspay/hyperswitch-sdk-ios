//
//  PaymentWidget.swift
//  hyperswitch
//
//  Created by Harshit Srivastava on 21/04/26.
//

import Foundation
import HyperswitchReactNative
import HyperswitchShared
import UIKit

public class PaymentWidget: UIControl {

    private let paymentSession: PaymentSession
    private let configuration: PaymentSheet.Configuration?
    private var configurationDict: [String: Any]?
    private(set) var widgetReactTag: NSNumber?
    private var rootView: UIView?
    private var initialProperties: [String: Any] = [:]
    private var confirmSequence = 0
    private var initCallback: ((PaymentExitPayload) -> Void)?
    private var confirmCompletion: ((PaymentExitPayload) -> Void)?
    private var confirmInFlight = false
    private var shouldProceedWithPaymentCallback: ((PaymentRequestData, @escaping (Bool) -> Void) -> Void)?
    private var reactManager: RNViewManager { RNViewManager.shared }
    private let events = PaymentEventHub()

    public init(
        paymentSession: PaymentSession,
        configuration: PaymentSheet.Configuration? = nil,
        completion: @escaping ((PaymentResult) -> Void)
    ) {
        self.paymentSession = paymentSession
        self.configuration = configuration
        self.configurationDict = nil
        self.initCallback = { completion($0.result) }
        super.init(frame: .zero)
        commonInit()
    }

    public init(
        paymentSession: PaymentSession,
        configurationDict: [String: Any]?,
        completion: @escaping ((PaymentResult) -> Void)
    ) {
        self.paymentSession = paymentSession
        self.configuration = nil
        self.configurationDict = configurationDict
        self.initCallback = { completion($0.result) }
        super.init(frame: .zero)
        commonInit()
    }

    /// Pass-through both ways: raw configuration in, and the bundle's raw results out.
    internal init(
        paymentSession: PaymentSession,
        configurationDict: [String: Any]?,
        rawCompletion: @escaping (PaymentExitPayload) -> Void
    ) {
        self.paymentSession = paymentSession
        self.configuration = nil
        self.configurationDict = configurationDict
        self.initCallback = rawCompletion
        super.init(frame: .zero)
        commonInit()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Receives every event listed in `configuration.subscriptionEvents`; pattern-match on `event.payload` for typed fields.
    /// Can be set at any time; events emitted before it is set are dropped.
    public func onChange(_ handler: @escaping (PaymentEvent) -> Void) {
        events.onChange = handler
    }

    /// Fires once the widget has finished loading (payment methods fetched); no subscription needed.
    /// Set after that, it is called at once.
    public func onReady(_ handler: @escaping () -> Void) {
        events.onReady = handler
    }

    /// Fires when focus enters the widget (moving between its fields does not re-fire); no subscription needed.
    public func onFocus(_ handler: @escaping () -> Void) {
        events.onFocus = handler
    }

    /// Fires when focus leaves the widget entirely (moving between its fields does not fire); no subscription needed.
    public func onBlur(_ handler: @escaping () -> Void) {
        events.onBlur = handler
    }

    public func shouldProceedWithPayment(_ callback: @escaping (PaymentRequestData, @escaping (Bool) -> Void) -> Void) {
        self.shouldProceedWithPaymentCallback = callback
    }

    private func commonInit() {

        let hyperswitchConfiguration = try? paymentSession.hyperswitchConfiguration?.toDictionary()
        let paymentSessionConfiguration = try? paymentSession.paymentSessionConfiguration.toDictionary()

        let sdkParams = paymentSession.sdkParams()

        var nativeConfig = try? configuration?.toDictionary()
        nativeConfig?["hideConfirmButton"] = true  // MARK: replace with `displayPayButton`
        configurationDict?["hideConfirmButton"] = true  // MARK: replace with `displayPayButton`

        let props: [String: Any] = [
            "type": "widgetPaymentSheet",
            "hyperswitchConfig": hyperswitchConfiguration as Any,
            "paymentSessionConfig": paymentSessionConfiguration as Any,
            "sdkParams": sdkParams,
            "configuration": configurationDict ?? nativeConfig as Any,
            "from": (configurationDict != nil) ? "rn" : "nativeWidget",
        ]

        self.initialProperties = ["props": props]
        self.rootView = reactManager.viewForModule(
            "hyperSwitch",
            initialProperties: initialProperties,
            owner: self
        )
        if let rootView = self.rootView {
            self.widgetReactTag = rootView.surfaceRootTag

            rootView.backgroundColor = .clear

            addSubview(rootView)

            rootView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                rootView.topAnchor.constraint(equalTo: topAnchor),
                rootView.bottomAnchor.constraint(equalTo: bottomAnchor),
                rootView.leadingAnchor.constraint(equalTo: leadingAnchor),
                rootView.trailingAnchor.constraint(equalTo: trailingAnchor),
            ])
        }
    }

    public func confirm(completion: ((PaymentResult) -> Void)? = nil) {
        confirm(rawCompletion: completion.map { completion in { completion($0.result) } })
    }

    /// `confirm(completion:)` for a pass-through caller: the bundle's raw result out.
    internal func confirm(rawCompletion completion: ((PaymentExitPayload) -> Void)?) {
        DispatchQueue.main.async {
            guard !self.confirmInFlight else {
                // The confirm in flight keeps its completion; this one is answered at once.
                completion?(
                    .failed(
                        error: Self.error(
                            "ALREADY_IN_PROGRESS",
                            "A confirm is already in progress for this widget"
                        )
                    )
                )
                return
            }
            self.confirmCompletion = completion
            guard let surface = self.rootView?.hostedSurface else {
                self.handleConfirmPaymentResponse(
                    .failed(
                        error: Self.error(
                            "WIDGET_UNAVAILABLE",
                            "The payment widget has no React root."
                        )
                    )
                )
                return
            }
            guard self.paymentSession.reactRuntime.updateIntentAttempt == nil else {
                // The session is between intents: the credentials this would confirm with are
                // about to be replaced, so the confirm would pay the old intent.
                self.handleNonTerminalResult(
                    .failed(
                        error: Self.error(
                            "UPDATE_IN_PROGRESS",
                            "An intent update is in progress; confirm after it completes"
                        )
                    )
                )
                return
            }
            self.confirmInFlight = true
            self.confirmSequence += 1
            var inner = self.initialProperties["props"] as? [String: Any] ?? [:]
            inner["paymentSessionConfig"] = (try? self.paymentSession.paymentSessionConfiguration.toDictionary()) as Any
            inner["widgetConfirm"] = ["attempt": self.confirmSequence]
            self.initialProperties["props"] = inner
            surface.properties = self.initialProperties
        }
    }

    internal func handleShouldProceedWithPayment(payload: String, callback: @escaping (Bool) -> Void) {
        if shouldProceedWithPaymentCallback == nil {
            callback(true)
        } else {
            if let data = payload.data(using: .utf8),
                let paymentRequestData = try? JSONDecoder().decode(PaymentRequestData.self, from: data)
            {
                shouldProceedWithPaymentCallback?(paymentRequestData, callback)
            }
        }
    }

    internal func handleNonTerminalResult(_ payload: PaymentExitPayload) {
        confirmInFlight = false
        let completion = confirmCompletion
        confirmCompletion = nil
        completion?(payload)
    }

    internal func handleConfirmPaymentResponse(_ payload: PaymentExitPayload) {
        confirmInFlight = false
        let completion = confirmCompletion ?? initCallback
        confirmCompletion = nil
        initCallback = nil
        completion?(payload)
        rootView?.removeFromSuperview()
        rootView = nil
        widgetReactTag = nil
    }

    private static func error(_ domain: String, _ message: String) -> NSError {
        .hyperswitch(domain, message)
    }
}

extension PaymentWidget: PaymentEventOwner {
    internal func dispatchPaymentEvent(type: String, payload: [String: Any]) {
        events.dispatch(type: type, payload: payload)
    }
}
