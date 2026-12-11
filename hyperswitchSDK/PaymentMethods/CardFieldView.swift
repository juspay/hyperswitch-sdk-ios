//
//  CardFieldView.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 21/09/26.
//

import Foundation
import HyperswitchShared
internal import React
import UIKit

/// One field of a `CardForm`. Get one from the form and place it like any other view. What
/// is typed into it cannot be read back; `state` says whether it is complete and valid.
public final class CardFieldView: UIView {

    public let elementType: CardElementType

    public var onReady: (() -> Void)?
    public var onChange: ((CardFieldState) -> Void)?
    public var onFocus: (() -> Void)?
    public var onBlur: (() -> Void)?

    /// The latest snapshot, or nil before the field has reported.
    public private(set) var state: CardFieldState?

    /// Not kept alive by its fields: the app holds the form, and releasing it clears the card,
    /// so its fields go blank (the form's screen goes, and a field without one draws nothing).
    private weak var form: CardForm?
    private var contentHeight: CGFloat = 0

    /// The options the field runs with: its own, laid over its form's defaults.
    private var options: CardFieldOptions
    /// The bundle has drawn this field, so it can take an update.
    private var drawn = false
    /// An `update` made before the field was drawn, sent once it is.
    private var updateWaiting = false

    internal init(form: CardForm, host: PaymentMethodsHost, elementType: CardElementType, options: CardFieldOptions) {
        self.form = form
        self.elementType = elementType
        self.options = options
        super.init(frame: .zero)

        /// A saved card stays out of the screen's first props, which React Native prints in
        /// development builds. It follows as an update once the field is drawn, as one chosen later would.
        var first = options
        first.savedCard = nil
        var props = first.props
        updateWaiting = options.savedCard != nil
        props["type"] = PaymentMethodsProtocol.fieldType
        props["protocolVersion"] = PaymentMethodsProtocol.version
        props["formId"] = form.formId
        props["elementType"] = elementType.rawValue

        let rootView = host.viewForModule(
            PaymentMethodsProtocol.fieldComponent,
            initialProperties: ["props": props],
            owner: self
        )
        /// The width is the app's to decide and the height is the field's: React measures the
        /// content at that width and the root view takes that height as its own.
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
        fatalError("Get a CardFieldView from a CardForm.")
    }

    /// The height its content asked for, so the view sizes itself in a stack or with
    /// Auto Layout; a height constraint of your own still wins.
    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: contentHeight > 0 ? contentHeight : UIView.noIntrinsicMetric)
    }

    /// Takes no room: the field shows nothing, because its form was released or its root could
    /// not be shown. As Android's field does once stopped.
    internal func collapse() {
        guard contentHeight != 0 else { return }
        contentHeight = 0
        invalidateIntrinsicContentSize()
    }

    public func focus() {
        form?.send(fieldCommand: "focus", for: elementType)
    }

    public func blur() {
        form?.send(fieldCommand: "blur", for: elementType)
    }

    public func clear() {
        form?.send(fieldCommand: "clear", for: elementType)
    }

    /// Changes the field's options. An option set in `options` replaces the field's; one left nil
    /// keeps it, so an option cannot be taken away once set (a `SavedCard` included): make a new
    /// field for that. Give a CVC field its `SavedCard` this way when the card is chosen after the
    /// field is on screen.
    public func update(_ options: CardFieldOptions) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.update(options) }
            return
        }
        self.options = options.over(self.options)
        if drawn {
            form?.sendUpdate(self.options, for: elementType)
        } else {
            updateWaiting = true
        }
    }
}

extension CardFieldView: PaymentMethodsEventTarget {

    internal func paymentMethodsEvent(_ name: String, payload: [String: Any]) {
        switch name {
        case PaymentMethodsProtocol.FieldEvent.ready:
            drawn = true
            if updateWaiting {
                updateWaiting = false
                form?.sendUpdate(options, for: elementType)
            }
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
            let height = CGFloat((payload["height"] as? NSNumber)?.doubleValue ?? 0)
            guard height != contentHeight else { return }
            contentHeight = height
            invalidateIntrinsicContentSize()

        case PaymentMethodsProtocol.FieldEvent.error:
            /// The bundle could not show this field: its root shows nothing, so the field takes no
            /// room, and the form's `onError` says why. The form keeps running.
            collapse()
            let message = payload["message"] as? String ?? "The card field could not be shown."
            form?.onError?(CardFormError(message: message, elementType: elementType))

        default:
            break
        }
    }
}
