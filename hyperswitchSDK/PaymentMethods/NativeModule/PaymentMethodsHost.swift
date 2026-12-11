//
//  PaymentMethodsHost.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 21/09/26.
//

import Foundation
import HyperswitchReactNative
import HyperswitchShared
internal import React
internal import ReactAppDependencyProvider
internal import React_RCTAppDelegate

internal final class PaymentMethodsHostDelegate: RCTDefaultReactNativeFactoryDelegate {

    internal weak var host: PaymentMethodsHost?

    @objc(getModuleInstanceFromClass:)
    internal func getModuleInstanceFromClass(_ moduleClass: AnyClass) -> AnyObject? {
        guard let host = host else { return nil }
        if let shimType = moduleClass as? (NSObject & PaymentMethodsModuleShim).Type {
            let shim = shimType.init()
            host.module.attach(to: shim)
            return shim
        }
        return nil
    }

    override func sourceURL(for bridge: RCTBridge) -> URL? {
        return bundleURL()
    }

    override func bundleURL() -> URL? {
        return HostEnvironment.bundleURL(for: .paymentMethods, anchor: PaymentMethodsHost.self, otaProvider: nil)
    }
}

/// The factory is its host's RCTHostDelegate. Answering the host's JS error callback here keeps
/// React Native from passing a fatal JavaScript error on to its exceptions manager, which calls
/// RCTFatal: in a release build that raises an NSException and ends the app. A render error never
/// gets here (the bundle's own boundary reports PM_FORM_ERROR or PM_FIELD_ERROR). RCTSetFatalHandler
/// is not used: it is process-wide, and the payment sheet's host shares it.
internal final class PaymentMethodsReactNativeFactory: RCTReactNativeFactory {

    internal weak var paymentMethodsHost: PaymentMethodsHost?

    @objc(host:didReceiveJSErrorStack:message:originalMessage:name:componentStack:exceptionId:isFatal:extraData:)
    internal func host(
        _ host: AnyObject?,
        didReceiveJSErrorStack stack: NSArray?,
        message: String?,
        originalMessage: String?,
        name: String?,
        componentStack: String?,
        exceptionId: UInt,
        isFatal: Bool,
        extraData: NSDictionary?
    ) {
        /// A non-fatal error changes nothing. Neither is logged here: its text can quote what a field
        /// held.
        guard isFatal else { return }
        paymentMethodsHost?.stopForms()
    }
}

/// The Payment Methods SDK's React host. A separate realm from the payments host: its own
/// bundle, its own native module, and none of the payments modules. Every form and every
/// field is one React root on it, told apart by root tag.
internal final class PaymentMethodsHost: NSObject, SurfaceHost {

    /// Created on first use and kept for the life of the process.
    internal static let shared = PaymentMethodsHost()

    internal let module = PaymentMethodsModuleImpl()

    private let delegate: PaymentMethodsHostDelegate

    internal lazy var factory: RCTReactNativeFactory = {
        let factory = PaymentMethodsReactNativeFactory(delegate: self.delegate)
        factory.paymentMethodsHost = self
        return factory
    }()

    /// The forms open on this host, so that a fatal JavaScript error can end them. Weakly held;
    /// read and changed on the main thread only.
    private let openForms = NSHashTable<CardForm>.weakObjects()

    private override init() {
        self.delegate = PaymentMethodsHostDelegate()
        super.init()
        self.delegate.dependencyProvider = RCTAppDependencyProvider()
        self.delegate.host = self
    }

    /// Boots the host, and with it the bundle, ahead of the first form. Idempotent.
    internal func warmUp() {
        DispatchQueue.main.async {
            self.factory.initializeHost()
        }
    }

    internal func opened(_ form: CardForm) {
        onMain { self.openForms.add(form) }
    }

    internal func ended(_ form: CardForm) {
        onMain { self.openForms.remove(form) }
    }

    /// A fatal JavaScript error: every open form ends, as a released form does, and its `onError`
    /// says why. The error itself goes no further (PaymentMethodsReactNativeFactory).
    internal func stopForms() {
        onMain {
            let forms = self.openForms.allObjects
            self.openForms.removeAllObjects()
            forms.forEach { $0.hostStopped("The card form stopped: the Payment Methods SDK hit an error.") }
        }
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    /// Creates one React root. [owner] is the native object every JS call carrying this
    /// root's tag resolves to; nothing else records which form or field a root belongs to.
    internal func viewForModule(_ moduleName: String, initialProperties: [String: Any]?, owner: AnyObject) -> UIView {
        let rootView = factory.rootViewFactory.view(
            withModuleName: moduleName,
            initialProperties: initialProperties
        )
        if let surface = rootView.hostedSurface {
            SurfaceOwners.attach(owner, to: surface)
        }
        return rootView
    }
}
