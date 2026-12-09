//
//  Appearance.swift
//  Hyperswitch
//

import Foundation
import UIKit

/// How the fields look. Mirrors the web SDK's `variables` and `labels`, with `container` and
/// `input` in place of the web's CSS rules.
///
/// Precedence, lowest first: the session's appearance, the `CardForm.Configuration`'s
/// appearance, `fields` for the field's type, then the field's own `CardFieldOptions.styles`.
public struct Appearance {

    /// Theme values shared by every field. Lengths are in points.
    public struct Variables {
        public var colorPrimary: UIColor?
        public var colorText: UIColor?
        public var colorDanger: UIColor?
        public var colorTextPlaceholder: UIColor?
        public var colorBackground: UIColor?
        public var borderColor: UIColor?
        public var borderRadius: CGFloat?
        /// A font family name, such as "Avenir Next".
        public var fontFamily: String?
        public var inputFieldHeight: CGFloat?

        public init(
            colorPrimary: UIColor? = nil,
            colorText: UIColor? = nil,
            colorDanger: UIColor? = nil,
            colorTextPlaceholder: UIColor? = nil,
            colorBackground: UIColor? = nil,
            borderColor: UIColor? = nil,
            borderRadius: CGFloat? = nil,
            fontFamily: String? = nil,
            inputFieldHeight: CGFloat? = nil
        ) {
            self.colorPrimary = colorPrimary
            self.colorText = colorText
            self.colorDanger = colorDanger
            self.colorTextPlaceholder = colorTextPlaceholder
            self.colorBackground = colorBackground
            self.borderColor = borderColor
            self.borderRadius = borderRadius
            self.fontFamily = fontFamily
            self.inputFieldHeight = inputFieldHeight
        }

        /// These values with `base` beneath them: a value set here wins, one left nil comes from `base`.
        internal func over(_ base: Variables?) -> Variables {
            guard let base else { return self }
            return Variables(
                colorPrimary: colorPrimary ?? base.colorPrimary,
                colorText: colorText ?? base.colorText,
                colorDanger: colorDanger ?? base.colorDanger,
                colorTextPlaceholder: colorTextPlaceholder ?? base.colorTextPlaceholder,
                colorBackground: colorBackground ?? base.colorBackground,
                borderColor: borderColor ?? base.borderColor,
                borderRadius: borderRadius ?? base.borderRadius,
                fontFamily: fontFamily ?? base.fontFamily,
                inputFieldHeight: inputFieldHeight ?? base.inputFieldHeight
            )
        }

        /// The bundle's colors for one scheme, in its names (core/types.ts `AppearanceColors`).
        fileprivate func colors(_ style: UIUserInterfaceStyle) -> [String: Any] {
            var colors: [String: Any] = [:]
            colors["primary"] = colorPrimary.map { cssColor($0, style) }
            colors["componentText"] = colorText.map { cssColor($0, style) }
            colors["error"] = colorDanger.map { cssColor($0, style) }
            colors["placeholderText"] = colorTextPlaceholder.map { cssColor($0, style) }
            colors["componentBackground"] = colorBackground.map { cssColor($0, style) }
            colors["componentBorder"] = borderColor.map { cssColor($0, style) }
            return colors
        }
    }

    public var variables: Variables?
    /// The default label behaviour of every field.
    public var labels: CardFieldOptions.LabelBehavior?
    /// Every field's outer view.
    public var container: ContainerStyle?
    /// Every field's text.
    public var input: InputStyle?
    /// Per-field overrides, keyed by type.
    public var fields: [CardElementType: FieldStyles]

    public init(
        variables: Variables? = nil,
        labels: CardFieldOptions.LabelBehavior? = nil,
        container: ContainerStyle? = nil,
        input: InputStyle? = nil,
        fields: [CardElementType: FieldStyles] = [:]
    ) {
        self.variables = variables
        self.labels = labels
        self.container = container
        self.input = input
        self.fields = fields
    }

    /// This appearance with `base` beneath it: a value set here wins, one left nil comes from `base`.
    internal func over(_ base: Appearance?) -> Appearance {
        guard let base else { return self }
        var merged: [CardElementType: FieldStyles] = base.fields
        for (type, styles) in fields {
            merged[type] = styles.over(base.fields[type])
        }
        return Appearance(
            variables: variables?.over(base.variables) ?? base.variables,
            labels: labels ?? base.labels,
            container: container?.over(base.container) ?? base.container,
            input: input?.over(base.input) ?? base.input,
            fields: merged
        )
    }

    /// The bundle's `Appearance` (core/types.ts): colors, shapes and font, then the style slots.
    internal var wire: [String: Any] {
        var wire: [String: Any] = [:]
        if let variables {
            let light = variables.colors(.light)
            let dark = variables.colors(.dark)
            if !light.isEmpty {
                /* The bundle draws a scheme from `light` when it has nothing of its own for it. */
                var schemes: [String: Any] = ["light": light]
                if !NSDictionary(dictionary: dark).isEqual(to: light) { schemes["dark"] = dark }
                wire["colors"] = schemes
            }
            var shapes: [String: Any] = [:]
            shapes["borderRadius"] = finite(variables.borderRadius)
            shapes["inputHeight"] = finite(variables.inputFieldHeight)
            if !shapes.isEmpty { wire["shapes"] = shapes }
            if let family = variables.fontFamily { wire["font"] = ["family": family] }
        }
        wire["labels"] = labels?.rawValue
        if let container = container?.wire, !container.isEmpty { wire["container"] = container }
        if let input = input?.wire, !input.isEmpty { wire["input"] = input }
        var fieldStyles: [String: Any] = [:]
        for (type, styles) in fields where !styles.wire.isEmpty {
            fieldStyles[type.rawValue] = styles.wire
        }
        if !fieldStyles.isEmpty { wire["fields"] = fieldStyles }
        return wire
    }
}

/// A field's outer view. Lengths are in points.
public struct ContainerStyle {
    public var backgroundColor: UIColor?
    public var borderColor: UIColor?
    public var borderWidth: CGFloat?
    public var borderRadius: CGFloat?

    public init(
        backgroundColor: UIColor? = nil,
        borderColor: UIColor? = nil,
        borderWidth: CGFloat? = nil,
        borderRadius: CGFloat? = nil
    ) {
        self.backgroundColor = backgroundColor
        self.borderColor = borderColor
        self.borderWidth = borderWidth
        self.borderRadius = borderRadius
    }

    internal func over(_ base: ContainerStyle?) -> ContainerStyle {
        guard let base else { return self }
        return ContainerStyle(
            backgroundColor: backgroundColor ?? base.backgroundColor,
            borderColor: borderColor ?? base.borderColor,
            borderWidth: borderWidth ?? base.borderWidth,
            borderRadius: borderRadius ?? base.borderRadius
        )
    }

    internal var wire: [String: Any] {
        var wire: [String: Any] = [:]
        wire["backgroundColor"] = backgroundColor.map(styleColor)
        wire["borderColor"] = borderColor.map(styleColor)
        wire["borderWidth"] = finite(borderWidth)
        wire["borderRadius"] = finite(borderRadius)
        return wire
    }
}

/// A field's text.
public struct InputStyle {
    public var textColor: UIColor?
    public var font: UIFont?

    public init(textColor: UIColor? = nil, font: UIFont? = nil) {
        self.textColor = textColor
        self.font = font
    }

    internal func over(_ base: InputStyle?) -> InputStyle {
        guard let base else { return self }
        return InputStyle(textColor: textColor ?? base.textColor, font: font ?? base.font)
    }

    internal var wire: [String: Any] {
        var wire: [String: Any] = [:]
        wire["color"] = textColor.map(styleColor)
        if let font {
            wire["fontSize"] = finite(font.pointSize)
            if font.familyName.hasPrefix(".") {
                /* The system font has no name React Native can look up; it is React Native's default,
                   so only its weight is passed. */
                wire["fontWeight"] = fontWeight(font)
            } else {
                /* React Native takes a font name where it expects a family, and the name keeps the weight. */
                wire["fontFamily"] = font.fontName
            }
        }
        return wire
    }
}

/// A field's own `container` and `input` styles.
public struct FieldStyles {
    public var container: ContainerStyle?
    public var input: InputStyle?

    public init(container: ContainerStyle? = nil, input: InputStyle? = nil) {
        self.container = container
        self.input = input
    }

    internal func over(_ base: FieldStyles?) -> FieldStyles {
        guard let base else { return self }
        return FieldStyles(
            container: container?.over(base.container) ?? base.container,
            input: input?.over(base.input) ?? base.input
        )
    }

    internal var wire: [String: Any] {
        var wire: [String: Any] = [:]
        if let container = container?.wire, !container.isEmpty { wire["container"] = container }
        if let input = input?.wire, !input.isEmpty { wire["input"] = input }
        return wire
    }
}

/// A number as the bundle reads it, or nil for NaN and infinity: JSON cannot carry them
/// (`JSONSerialization` raises an exception that `try?` does not catch), so such a value counts as
/// unset, as on Android.
internal func finite(_ value: CGFloat?) -> Double? {
    guard let value, value.isFinite else { return nil }
    return Double(value)
}

/// A color as React Native reads it, as this scheme shows it.
internal func cssColor(_ color: UIColor, _ style: UIUserInterfaceStyle) -> String {
    let resolved = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    let channel = { (value: CGFloat) in Int((min(max(value, 0), 1) * 255).rounded()) }
    return String(format: "rgba(%d, %d, %d, %.3f)", channel(red), channel(green), channel(blue), Double(min(max(alpha, 0), 1)))
}

/// A color for a React Native style. A system color that changes with the scheme stays dynamic,
/// in the form `DynamicColorIOS` gives.
internal func styleColor(_ color: UIColor) -> Any {
    let light = cssColor(color, .light)
    let dark = cssColor(color, .dark)
    return light == dark ? light : ["dynamic": ["light": light, "dark": dark]]
}

private func fontWeight(_ font: UIFont) -> String {
    let traits = font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
    let weight = (traits?[.weight] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
    let steps: [(CGFloat, String)] = [
        (UIFont.Weight.ultraLight.rawValue, "100"), (UIFont.Weight.thin.rawValue, "200"),
        (UIFont.Weight.light.rawValue, "300"), (UIFont.Weight.regular.rawValue, "400"),
        (UIFont.Weight.medium.rawValue, "500"), (UIFont.Weight.semibold.rawValue, "600"),
        (UIFont.Weight.bold.rawValue, "700"), (UIFont.Weight.heavy.rawValue, "800"),
        (UIFont.Weight.black.rawValue, "900"),
    ]
    return steps.min { abs($0.0 - weight) < abs($1.0 - weight) }?.1 ?? "400"
}
