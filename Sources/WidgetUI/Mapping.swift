import AppKit
import SwiftUI
import WidgetCore

extension StackAlignment {
    var horizontal: HorizontalAlignment {
        switch self {
        case .leading: return .leading
        case .trailing: return .trailing
        default: return .center
        }
    }

    var vertical: VerticalAlignment {
        switch self {
        case .top: return .top
        case .bottom: return .bottom
        default: return .center
        }
    }
}

extension FontWeight {
    var swiftUI: Font.Weight {
        switch self {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        }
    }
}

extension FontSpec {
    var swiftUI: Font {
        let d: Font.Design
        switch design {
        case .default: d = .default
        case .rounded: d = .rounded
        case .monospaced: d = .monospaced
        case .serif: d = .serif
        }
        return .system(size: size, weight: weight.swiftUI, design: d)
    }
}

extension FixedColor {
    var swiftUI: Color {
        switch self {
        case .rgba(let r, let g, let b, let a): return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
        case .primary: return .primary
        case .secondary: return .secondary
        case .accent: return .accentColor
        }
    }
}

extension BackgroundMaterial {
    var appKit: NSVisualEffectView.Material {
        switch self {
        case .hudWindow: return .hudWindow
        case .popover: return .popover
        case .menu: return .menu
        case .sidebar: return .sidebar
        case .headerView: return .headerView
        case .sheet: return .sheet
        case .windowBackground: return .windowBackground
        case .titlebar: return .titlebar
        case .selection: return .selection
        case .contentBackground: return .contentBackground
        case .underWindowBackground: return .underWindowBackground
        case .underPageBackground: return .underPageBackground
        case .toolTip: return .toolTip
        case .fullScreenUI: return .fullScreenUI
        }
    }
}
