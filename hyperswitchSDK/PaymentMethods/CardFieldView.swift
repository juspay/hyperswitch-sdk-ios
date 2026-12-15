//
//  CardFieldView.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 21/09/26.
//

import Foundation
import HyperswitchReactNative
import HyperswitchShared
internal import React
import UIKit

/// One field of a `CardForm`. Make one with its form and place it like any other view. What
/// is typed into it cannot be read back; `state` says whether it is complete and valid.
public final class CardFieldView: UIView {

    public let elementType: CardElementType

    public var onReady: (() -> Void)?
    public var onChange: ((CardFieldState) -> Void)?
    public var onFocus: (() -> Void)?
    public var onBlur: (() -> Void)?

    /// The latest snapshot, or nil before the field has reported.
    public private(set) var state: CardFieldState?

    /// A field keeps its form alive, so a form ends once it and its fields are released.
    private let form: CardForm
    private var rootView: UIView?
    private var initialProperties: [String: Any] = [:]
    private var requestSequence = 0
    private var contentHeight: CGFloat = 0

    /// A field of `form`. A form takes one field of each type, and `options.unstyled` left nil
    /// takes the form's.
    public init(form: CardForm, elementType: CardElementType, options: CardFieldOptions = CardFieldOptions()) {
        self.form = form
        self.elementType = elementType
        super.init(frame: .zero)

        var options = options
        options.unstyled = options.unstyled ?? form.unstyled
        var props = (try? options.toDictionary()) ?? [:]
        props["type"] = PaymentMethodsProtocol.fieldType
        props["protocolVersion"] = PaymentMethodsProtocol.version
        props["formTag"] = form.formTag
        props["elementType"] = elementType.rawValue

        self.initialProperties = ["props": props]
        let rootView = form.host.viewForModule(
            PaymentMethodsProtocol.fieldComponent,
            initialProperties: initialProperties,
            owner: self
        )
        self.rootView = rootView
        // The app sets the width; the content sets the height.
        (rootView as? RCTSurfaceHostingProxyRootView)?.sizeFlexibility = .height
        rootView.backgroundColor = .clear
        rootView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rootView)
        NSLayoutConstraint.activate([
            rootView.topAnchor.constraint(equalTo: topAnchor),
            rootView.bottomAnchor.constraint(equalTo: bottomAnchor),
            rootView.leadingAnchor.constraint(equalTo: leadingAnchor),
            rootView.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The height its content asked for; a height constraint of your own still wins.
    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: contentHeight > 0 ? contentHeight : UIView.noIntrinsicMetric)
    }

    public func focus() {
        request("focus")
    }

    public func blur() {
        request("blur")
    }

    public func clear() {
        request("clear")
    }

    /// Changes the field's options. An option set in `options` replaces the field's; one left
    /// nil keeps it.
    public func update(_ options: CardFieldOptions) {
        guard let changed = try? options.toDictionary() else { return }
        onMain { [self] in
            var inner = initialProperties["props"] as? [String: Any] ?? [:]
            for (name, value) in changed {
                // A nested map merges one level, so its other keys are kept.
                if let value = value as? [String: Any], let current = inner[name] as? [String: Any] {
                    inner[name] = current.merging(value) { _, new in new }
                } else {
                    inner[name] = value
                }
            }
            send(inner)
        }
    }

    /// Asked before the field is drawn, it runs once it is. Requests run in the order asked.
    private func request(_ name: String) {
        onMain { [self] in
            requestSequence += 1
            var inner = initialProperties["props"] as? [String: Any] ?? [:]
            inner[name] = ["attempt": requestSequence]
            send(inner)
        }
    }

    private func send(_ props: [String: Any]) {
        initialProperties["props"] = props
        rootView?.hostedSurface?.properties = initialProperties
    }

    private func setContentHeight(_ height: CGFloat) {
        guard height != contentHeight else { return }
        contentHeight = height
        invalidateIntrinsicContentSize()
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}

extension CardFieldView: PaymentMethodsEventTarget {

    internal func paymentMethodsEvent(_ name: String, payload: [String: Any]) {
        switch name {
        case PaymentMethodsProtocol.FieldEvent.ready:
            onReady?()

        case PaymentMethodsProtocol.FieldEvent.change:
            guard let next = CardFieldState(payload), next != state else { return }
            state = next
            onChange?(next)

        case PaymentMethodsProtocol.FieldEvent.focus:
            onFocus?()

        case PaymentMethodsProtocol.FieldEvent.blur:
            onBlur?()

        case PaymentMethodsProtocol.FieldEvent.layout:
            // Zero once the field draws nothing, which it does when its form has ended.
            setContentHeight(CGFloat((payload["height"] as? NSNumber)?.doubleValue ?? 0))

        case PaymentMethodsProtocol.FieldEvent.error:
            // Only this field failed: it takes no room and the form keeps running.
            setContentHeight(0)
            let message = payload["message"] as? String ?? "The card field could not be shown."
            form.onError?(CardFormError(message: message, elementType: elementType))

        default:
            break
        }
    }
}
