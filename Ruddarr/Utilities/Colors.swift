import SwiftUI

struct SheetBackgroundStyle: ShapeStyle {
    func resolve(in env: EnvironmentValues) -> some ShapeStyle {
        if env.colorScheme == .dark {
            AnyShapeStyle(.systemBackground)
        } else {
            AnyShapeStyle(.ultraThinMaterial)
        }
    }
}

extension ShapeStyle where Self == SheetBackgroundStyle {
    static var sheetBackground: SheetBackgroundStyle { .init() }
}

extension ShapeStyle where Self == Color {
    static var systemPurple: Color { Color(red: 88 / 255, green: 86 / 255, blue: 215 / 255) }

#if os(iOS)
    static var card: Color { .quaternarySystemFill }
    static var elevatedCard: Color { .tertiarySystemFill }
    static var label: Color { Color(UIColor.label) }

    static var darkGray: Color { Color(UIColor.darkGray) }
    static var darkText: Color { Color(UIColor.darkText) }

    static var lightGray: Color { Color(UIColor.lightGray) }
    static var lightText: Color { Color(UIColor.lightText) }

    static var systemFill: Color { Color(UIColor.systemFill) }
    static var secondarySystemFill: Color { Color(UIColor.secondarySystemFill) }
    static var tertiarySystemFill: Color { Color(UIColor.tertiarySystemFill) }
    static var quaternarySystemFill: Color { Color(UIColor.quaternarySystemFill) }

    static var systemBackground: Color { Color(UIColor.systemBackground) }
    static var secondarySystemBackground: Color { Color(UIColor.secondarySystemBackground) }
    static var tertiarySystemBackground: Color { Color(UIColor.tertiarySystemBackground) }

    static var systemGroupedBackground: Color { Color(UIColor.systemGroupedBackground) }
    static var secondarySystemGroupedBackground: Color { Color(UIColor.secondarySystemGroupedBackground) }

    static var buttonFill: Color { Color(UIColor.secondarySystemFill) }
#elseif os(tvOS)
    // tvOS has no system fill or background colors, approximate them
    static var card: Color { .quaternarySystemFill }
    static var elevatedCard: Color { .tertiarySystemFill }
    static var label: Color { Color(UIColor.label) }

    static var darkGray: Color { Color(UIColor.darkGray) }
    static var darkText: Color { Color(UIColor.secondaryLabel) }

    static var lightGray: Color { Color(UIColor.lightGray) }
    static var lightText: Color { Color(UIColor.secondaryLabel) }

    static var systemFill: Color { Color.primary.opacity(0.2) }
    static var secondarySystemFill: Color { Color.primary.opacity(0.16) }
    static var tertiarySystemFill: Color { Color.primary.opacity(0.12) }
    static var quaternarySystemFill: Color { Color.primary.opacity(0.08) }

    static var systemBackground: Color { .clear }
    static var secondarySystemBackground: Color { .clear }
    static var tertiarySystemBackground: Color { .clear }

    static var systemGroupedBackground: Color { .clear }
    static var secondarySystemGroupedBackground: Color { .clear }

    static var buttonFill: Color { .secondarySystemFill }
#else
    static var card: Color { .tertiarySystemFill }
    static var elevatedCard: Color { .secondarySystemFill }
    static var label: Color { Color(NSColor.labelColor) }

    static var darkGray: Color { Color(NSColor.darkGray) }
    static var darkText: Color { Color(NSColor.secondaryLabelColor) }

    static var lightGray: Color { Color(NSColor.lightGray) }
    static var lightText: Color { Color(NSColor.secondaryLabelColor) }

    static var systemFill: Color { Color(NSColor.systemFill) }
    static var secondarySystemFill: Color { Color(NSColor.secondarySystemFill) }
    static var tertiarySystemFill: Color { Color(NSColor.tertiarySystemFill) }
    static var quaternarySystemFill: Color { Color(NSColor.quaternarySystemFill) }

    static var systemBackground: Color { Color(NSColor.windowBackgroundColor) }
    static var secondarySystemBackground: Color { Color(NSColor.controlBackgroundColor) }
    static var tertiarySystemBackground: Color { Color(NSColor.underPageBackgroundColor) }

    static var systemGroupedBackground: Color { Color(NSColor.windowBackgroundColor) }
    static var secondarySystemGroupedBackground: Color { Color(NSColor.controlBackgroundColor) }

    static var buttonFill: Color { .systemFill }
#endif
}
