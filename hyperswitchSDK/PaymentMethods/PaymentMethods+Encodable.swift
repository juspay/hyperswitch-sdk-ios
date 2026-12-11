//
//  PaymentMethods+Encodable.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 11/12/26.
//

import HyperswitchShared
import UIKit

// MARK: - HyperswitchConfiguration -> { publishableKey, profileId, customEndpoints, environment }

extension HyperswitchConfiguration {
    /// The configuration with the environment as the Payment Methods bundle names it.
    internal func paymentMethodsDictionary() -> [String: Any] {
        var dictionary = (try? toDictionary()) ?? [:]
        dictionary["environment"] = environment?.paymentMethodsName
        return dictionary
    }
}

extension HyperswitchEnvironment {
    fileprivate var paymentMethodsName: String {
        switch self {
        case .production: return "PROD"
        case .sandbox: return "SANDBOX"
        case .integ: return "INTEG"
        }
    }
}

// MARK: - VaultDetails -> { vaultType, vaultData: {...} }

extension VaultDetails: Encodable {
    private enum Keys: String, CodingKey {
        case vaultType, vaultData
    }
    private enum DataKeys: String, CodingKey {
        case sdkAuthorization, vaultId, environment, routeId, cname
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        var data = c.nestedContainer(keyedBy: DataKeys.self, forKey: .vaultData)
        switch self {
        case .hyperswitch(let sdkAuthorization, let environment):
            try c.encode("hyperswitch", forKey: .vaultType)
            try data.encode(sdkAuthorization, forKey: .sdkAuthorization)
            try data.encodeIfPresent(environment?.paymentMethodsName, forKey: .environment)
        case .vgs(let vaultId, let environment, let routeId, let cname):
            try c.encode("vgs", forKey: .vaultType)
            try data.encode(vaultId, forKey: .vaultId)
            try data.encodeIfPresent(environment, forKey: .environment)
            try data.encodeIfPresent(routeId, forKey: .routeId)
            try data.encodeIfPresent(cname, forKey: .cname)
        }
    }
}

// MARK: - Appearance -> { colors, shapes, font, labels, container, input, fields }

extension CardForm.Appearance: Encodable {
    private enum Keys: String, CodingKey {
        case colors, shapes, font, labels, container, input, fields
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(colors, forKey: .colors)
        try c.encode(shapes, forKey: .shapes)
        try c.encode(font, forKey: .font)
        try c.encodeIfPresent(labels, forKey: .labels)
        try c.encodeIfPresent(container, forKey: .container)
        try c.encodeIfPresent(input, forKey: .input)
        // Keyed by the type's name: a dictionary with any other key is encoded as an array.
        try c.encode(Dictionary(uniqueKeysWithValues: fields.map { ($0.key.rawValue, $0.value) }), forKey: .fields)
    }

    /// This appearance over `base`: a value set here wins and one left nil comes from `base`.
    internal func toDictionary(over base: CardForm.Appearance) -> [String: Any] {
        ((try? base.toDictionary()) ?? [:]).overlaid(with: (try? toDictionary()) ?? [:])
    }
}

// MARK: - Colors -> { light: {...}, dark: {...} }

extension CardForm.Appearance.Colors: Encodable {
    private enum ColorKeys: String, CodingKey {
        case primary, componentBackground, componentBorder, componentText, placeholderText, error
    }

    public func encode(to encoder: Encoder) throws {
        var root = encoder.container(keyedBy: SchemeKey.self)
        let schemes: [(SchemeKey, UIUserInterfaceStyle)] = [(.light, .light), (.dark, .dark)]
        for (key, style) in schemes {
            var c = root.nestedContainer(keyedBy: ColorKeys.self, forKey: key)
            try c.encodeIfPresent(primary?.hex(for: style), forKey: .primary)
            try c.encodeIfPresent(componentBackground?.hex(for: style), forKey: .componentBackground)
            try c.encodeIfPresent(componentBorder?.hex(for: style), forKey: .componentBorder)
            try c.encodeIfPresent(componentText?.hex(for: style), forKey: .componentText)
            try c.encodeIfPresent(placeholderText?.hex(for: style), forKey: .placeholderText)
            try c.encodeIfPresent(error?.hex(for: style), forKey: .error)
        }
    }
}

private extension Dictionary where Key == String, Value == Any {
    /// Lays `other` over this dictionary: nested dictionaries merge key by key, any other value replaces.
    func overlaid(with other: [String: Any]) -> [String: Any] {
        merging(other) { current, new in
            guard let current = current as? [String: Any], let new = new as? [String: Any] else { return new }
            return current.overlaid(with: new)
        }
    }
}

// MARK: - CardFieldOptions -> { placeholder, label, ..., options: { cardBrandIcon, savedCard }, styles }

extension CardFieldOptions: Encodable {
    private enum Keys: String, CodingKey {
        case placeholder, label, labelBehavior, errorDisplay, unstyled, cvcIcon, options, styles
    }
    private enum OptionKeys: String, CodingKey {
        case cardBrandIcon, savedCard
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encodeIfPresent(placeholder, forKey: .placeholder)
        try c.encodeIfPresent(label, forKey: .label)
        try c.encodeIfPresent(labelBehavior, forKey: .labelBehavior)
        try c.encodeIfPresent(errorDisplay, forKey: .errorDisplay)
        try c.encodeIfPresent(unstyled, forKey: .unstyled)
        try c.encodeIfPresent(cvcIcon, forKey: .cvcIcon)
        if cardBrandIcon != nil || savedCard != nil {
            var options = c.nestedContainer(keyedBy: OptionKeys.self, forKey: .options)
            try options.encodeIfPresent(cardBrandIcon, forKey: .cardBrandIcon)
            try options.encodeIfPresent(savedCard, forKey: .savedCard)
        }
        try c.encodeIfPresent(styles, forKey: .styles)
    }
}

// MARK: - SavedCard -> { paymentMethodToken, paymentMethodData: { card: { cardNetwork } } }

extension SavedCard: Encodable {
    private enum Keys: String, CodingKey {
        case paymentMethodToken, paymentMethodData
    }
    private enum DataKeys: String, CodingKey {
        case card
    }
    private enum CardKeys: String, CodingKey {
        case cardNetwork
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(paymentMethodToken, forKey: .paymentMethodToken)
        guard let cardNetwork else { return }
        var data = c.nestedContainer(keyedBy: DataKeys.self, forKey: .paymentMethodData)
        var card = data.nestedContainer(keyedBy: CardKeys.self, forKey: .card)
        try card.encode(cardNetwork, forKey: .cardNetwork)
    }
}

// MARK: - ContainerStyle -> { backgroundColor, borderColor, borderWidth, borderRadius }

extension ContainerStyle: Encodable {
    private enum Keys: String, CodingKey {
        case backgroundColor, borderColor, borderWidth, borderRadius
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encodeColor(backgroundColor, forKey: .backgroundColor)
        try c.encodeColor(borderColor, forKey: .borderColor)
        try c.encodeIfPresent(borderWidth, forKey: .borderWidth)
        try c.encodeIfPresent(borderRadius, forKey: .borderRadius)
    }
}

// MARK: - InputStyle -> { color, fontSize, fontFamily | fontWeight }

extension InputStyle: Encodable {
    private enum Keys: String, CodingKey {
        case color, fontSize, fontFamily, fontWeight
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encodeColor(textColor, forKey: .color)
        guard let font else { return }
        try c.encode(font.pointSize, forKey: .fontSize)
        if font.familyName.hasPrefix(".") {
            // The system font has no name React Native can look up. It is React Native's
            // default, so only its weight is sent.
            try c.encode(font.reactNativeWeight, forKey: .fontWeight)
        } else {
            // React Native resolves a font name as a family, and the name carries the weight.
            try c.encode(font.fontName, forKey: .fontFamily)
        }
    }
}

// MARK: - Style values

/// Light/dark scheme keys for the `{ light, dark }` color schema.
private enum SchemeKey: String, CodingKey {
    case light, dark
}

/// React Native's dynamic color: `{ dynamic: { light, dark } }`, as `DynamicColorIOS` returns it.
private enum DynamicColorKey: String, CodingKey {
    case dynamic
}

private extension KeyedEncodingContainer {
    /// A style has no `{ light, dark }` schema, so a color that differs between the schemes is
    /// encoded as React Native's dynamic color.
    mutating func encodeColor(_ color: UIColor?, forKey key: Key) throws {
        guard let color else { return }
        let light = color.hex(for: .light)
        let dark = color.hex(for: .dark)
        guard light != dark else {
            try encodeIfPresent(light, forKey: key)
            return
        }
        var root = nestedContainer(keyedBy: DynamicColorKey.self, forKey: key)
        var schemes = root.nestedContainer(keyedBy: SchemeKey.self, forKey: .dynamic)
        try schemes.encodeIfPresent(light, forKey: .light)
        try schemes.encodeIfPresent(dark, forKey: .dark)
    }
}

private extension UIFont {
    /// The font's weight as a React Native `fontWeight`, "100" to "900".
    var reactNativeWeight: String {
        let traits = fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        let weight = (traits?[.weight] as? NSNumber).map { CGFloat($0.doubleValue) } ?? UIFont.Weight.regular.rawValue
        let weights: [(UIFont.Weight, String)] = [
            (.ultraLight, "100"), (.thin, "200"), (.light, "300"), (.regular, "400"), (.medium, "500"),
            (.semibold, "600"), (.bold, "700"), (.heavy, "800"), (.black, "900"),
        ]
        return weights.min { abs($0.0.rawValue - weight) < abs($1.0.rawValue - weight) }?.1 ?? "400"
    }
}
