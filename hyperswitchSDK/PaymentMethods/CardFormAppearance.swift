//
//  CardFormAppearance.swift
//  Hyperswitch
//
//  Created by Harshit Srivastava on 11/12/26.
//

import UIKit

public extension CardForm {

    /// Describes the appearance of the fields of a card form.
    ///
    /// Precedence, lowest first: the session's appearance, the `CardForm.Configuration`'s
    /// appearance, `fields` for the field's type, then the field's own `CardFieldOptions.styles`.
    struct Appearance {

        /// Creates a `CardForm.Appearance` with default values
        public init() {}

        /// Describes the colors of the fields (resolved per light/dark scheme)
        public var colors: Colors = Colors()

        /// The corner radius and height of the fields
        public var shapes: Shapes = Shapes()

        /// Describes the appearance of fonts in the fields
        public var font: Font = Font()

        /// The label behaviour of every field
        public var labels: CardFieldOptions.LabelBehavior?

        /// The style of every field's outer view
        public var container: ContainerStyle?

        /// The style of every field's text
        public var input: InputStyle?

        /// The styles of one type of field. They override `container` and `input`.
        public var fields: [CardElementType: FieldStyles] = [:]

        // MARK: Colors

        /// Describes the colors of the fields.
        /// Each color may be a plain `UIColor` (applied to both schemes) or a dynamic
        /// `UIColor` (resolved differently for light and dark).
        public struct Colors {

            /// Creates a `CardForm.Appearance.Colors` with default values
            public init() {}

            /// The primary color used throughout the fields
            public var primary: UIColor?

            /// The color used for the background of the fields
            public var componentBackground: UIColor?

            /// The border color of the fields
            public var componentBorder: UIColor?

            /// The color of the text typed into the fields
            public var componentText: UIColor?

            /// The color used for placeholder text
            public var placeholderText: UIColor?

            /// The color used to indicate errors
            public var error: UIColor?
        }

        // MARK: Shapes

        /// Corner radius and height of the fields.
        public struct Shapes: Encodable {

            /// Creates a `CardForm.Appearance.Shapes` with default values
            public init() {}

            /// The corner radius of the fields
            public var borderRadius: CGFloat?

            /// The height of the fields in points
            public var inputHeight: CGFloat?
        }

        // MARK: Fonts

        /// Describes the appearance of fonts in the fields
        public struct Font: Encodable {

            /// Creates a `CardForm.Appearance.Font` with default values
            public init() {}

            /// The font family used throughout the fields (e.g. "Avenir Next")
            public var family: String?
        }
    }
}

// MARK: - Field styles

/// Describes the styles of a card field.
public struct FieldStyles: Encodable {

    /// Creates a `FieldStyles`; a style left nil keeps its default
    public init(container: ContainerStyle? = nil, input: InputStyle? = nil) {
        self.container = container
        self.input = input
    }

    /// The style of the field's outer view
    public var container: ContainerStyle?

    /// The style of the field's text
    public var input: InputStyle?
}

/// Describes the outer view of a card field. Lengths are in points.
public struct ContainerStyle {

    /// Creates a `ContainerStyle`; a value left nil keeps its default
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

    /// The background color of the field
    public var backgroundColor: UIColor?

    /// The border color of the field
    public var borderColor: UIColor?

    /// The border width of the field
    public var borderWidth: CGFloat?

    /// The corner radius of the field
    public var borderRadius: CGFloat?
}

/// Describes the text of a card field.
public struct InputStyle {

    /// Creates an `InputStyle`; a value left nil keeps its default
    public init(textColor: UIColor? = nil, font: UIFont? = nil) {
        self.textColor = textColor
        self.font = font
    }

    /// The color of the text typed into the field
    public var textColor: UIColor?

    /// The font of the text typed into the field
    public var font: UIFont?
}
