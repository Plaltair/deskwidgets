import Foundation

/// A fully parsed and validated widget file.
public struct WidgetDefinition: Equatable, Sendable {
    public var name: String
    public var position: WidgetAnchor
    public var offset: Offset
    public var display: DisplaySelector
    public var clickThrough: Bool
    public var source: SourceSpec?
    /// Overrides the global `theme` for this widget.
    public var theme: ThemeMode?
    /// Overrides the global `accent` for this widget.
    public var accent: FixedColor?
    public var layout: LayoutNode

    public init(name: String, position: WidgetAnchor = .topLeft, offset: Offset = .zero,
                display: DisplaySelector = .main, clickThrough: Bool = false,
                source: SourceSpec? = nil, theme: ThemeMode? = nil, accent: FixedColor? = nil,
                layout: LayoutNode) {
        self.theme = theme
        self.accent = accent
        self.name = name
        self.position = position
        self.offset = offset
        self.display = display
        self.clickThrough = clickThrough
        self.source = source
        self.layout = layout
    }
}

public struct Offset: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public static let zero = Offset(x: 0, y: 0)
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

/// Which display a widget is placed on.
public enum DisplaySelector: Equatable, Sendable {
    case main
    /// Zero-based index into the connected displays.
    case index(Int)
    /// Localized display name, as shown in System Settings.
    case named(String)
}

/// Light/dark appearance of a widget.
public enum ThemeMode: String, CaseIterable, Sendable { case system, light, dark }

/// How a script's output is read. `auto`, the default, is JSON when it starts with `{` or `[`
/// (or is a lone JSON value) and `name=value` lines otherwise; `text` and `lines` must be asked for.
public enum SourceFormat: String, CaseIterable, Sendable { case auto, json, keys, text, lines }

/// Where a widget gets its data from.
/// Something that happens on the Mac and makes a widget read its data again at once (`source.on`).
/// A closed set: an event decides only *when* the script runs, never what runs.
public enum SourceEvent: Equatable, Sendable {
    /// A file, or anything inside a folder, changes. `~` is the home folder; a relative path starts
    /// from the widget's folder.
    case file(String)
    /// The power adapter is plugged in or removed, or the battery's state changes.
    case power
    /// The date changes.
    case day
    /// The connection changes: it drops, comes back, or moves to another network.
    case network
    /// A disk or a disk image is mounted, ejected or renamed.
    case volumes
    /// An app opens, quits or comes to the front.
    case apps
    /// A display is connected or removed, or its resolution changes.
    case displays
    /// The Mac switches between the light and the dark appearance.
    case appearance
    /// Music or Spotify starts, pauses or changes song.
    case music
    /// The output volume or mute changes, or sound goes to another device.
    case sound

    /// Every event that is written as one word: all but `file`, which needs a path.
    public static let named: [SourceEvent] = [.power, .day, .network, .volumes, .apps, .displays,
                                              .appearance, .music, .sound]

    /// The word for it in `source.on`; `nil` for `file`.
    public var name: String? {
        switch self {
        case .file: nil
        case .power: "power"
        case .day: "day"
        case .network: "network"
        case .volumes: "volumes"
        case .apps: "apps"
        case .displays: "displays"
        case .appearance: "appearance"
        case .music: "music"
        case .sound: "sound"
        }
    }
}

public struct SourceSpec: Equatable, Sendable {
    public static let minimumInterval: TimeInterval = 0.5
    /// `interval: never`: no timer, the script runs at start, on wake and on its events.
    public static let never: TimeInterval = .infinity
    public var script: String
    public var interval: TimeInterval
    public var timeout: TimeInterval
    public var format: SourceFormat
    /// Events that run the script besides the interval.
    public var on: [SourceEvent]

    public init(script: String, interval: TimeInterval = 5, timeout: TimeInterval = 5,
                format: SourceFormat = .auto, on: [SourceEvent] = []) {
        self.script = script
        self.interval = interval
        self.timeout = timeout
        self.format = format
        self.on = on
    }
}

// MARK: - Layout tree

/// One node of the layout tree: what it is, plus style shared by every node.
public struct LayoutNode: Equatable, Sendable {
    public indirect enum Kind: Equatable, Sendable {
        case vstack(StackSpec)
        case hstack(StackSpec)
        case zstack(ZStackSpec)
        case text(TextSpec)
        case gauge(GaugeSpec)
        case image(ImageSpec)
        case icon(IconSpec)
        case bar(BarSpec)
        case button(ButtonSpec)
        case field(FieldSpec)
        case folder(FolderSpec)
        case console(ConsoleSpec)
        case sparkline(SparklineSpec)
        case shape(ShapeSpec)
        case list(ListSpec)
        case spacer(minLength: Double?)
    }

    public var kind: Kind
    public var style: Style

    public init(_ kind: Kind, style: Style = Style()) {
        self.kind = kind
        self.style = style
    }
}

public enum StackAlignment: String, Sendable { case leading, center, trailing, top, bottom }

public struct StackSpec: Equatable, Sendable {
    public var spacing: Double?
    public var alignment: StackAlignment
    public var children: [LayoutNode]
    public init(spacing: Double? = nil, alignment: StackAlignment = .center, children: [LayoutNode]) {
        self.spacing = spacing
        self.alignment = alignment
        self.children = children
    }
}

/// Where children sit inside a `zstack`. Written in files as `top-leading`, `center`, …
public enum ZStackAlignment: String, CaseIterable, Sendable {
    case center, top, bottom, leading, trailing
    case topLeading = "top-leading", topTrailing = "top-trailing"
    case bottomLeading = "bottom-leading", bottomTrailing = "bottom-trailing"
}

public struct ZStackSpec: Equatable, Sendable {
    public var alignment: ZStackAlignment
    /// Drawn back to front: the first child is at the back.
    public var children: [LayoutNode]
    public init(alignment: ZStackAlignment = .center, children: [LayoutNode]) {
        self.alignment = alignment
        self.children = children
    }
}

/// A circular progress indicator.
public struct GaugeSpec: Equatable, Sendable {
    public var value: String
    public var max: Double
    /// Diameter in points.
    public var size: Double
    public var lineWidth: Double
    public var color: ColorValue?
    /// Optional text in the middle (may contain templates).
    public var label: String?
    public init(value: String, max: Double = 100, size: Double = 56, lineWidth: Double = 6,
                color: ColorValue? = nil, label: String? = nil) {
        self.value = value; self.max = max; self.size = size
        self.lineWidth = lineWidth; self.color = color; self.label = label
    }
}

/// A small line chart.
///
/// The numbers come from one of two places: `values` is a template that gives a list of numbers
/// (the script keeps the history), or `value` is a single number that DeskWidgets remembers each time
/// the data refreshes, keeping the last `points`.
public struct SparklineSpec: Equatable, Sendable {
    public var values: String?
    public var value: String?
    public var points: Int
    /// Fixed ends of the vertical range; `nil` follows the data.
    public var min: Double?
    public var max: Double?
    public var color: ColorValue?
    public var lineWidth: Double
    /// Shades the area under the line.
    public var fill: Bool
    public static let defaultSize = (width: 120.0, height: 28.0)
    public init(values: String? = nil, value: String? = nil, points: Int = 30, min: Double? = nil, max: Double? = nil,
                color: ColorValue? = nil, lineWidth: Double = 1.5, fill: Bool = false) {
        self.values = values; self.value = value; self.points = points; self.min = min; self.max = max
        self.color = color; self.lineWidth = lineWidth; self.fill = fill
    }
}

/// One copy of `item` for each entry of a list in the data. Inside `item`, templates can use
/// `item` (the entry), `index` (0, 1, 2…) and `number` (1, 2, 3…).
///
/// With `range` instead of `items`, the list needs no data: it repeats `item` that many times, with
/// `index` from 0 and `number` from 1 (a clock face is 60 ticks and 12 numbers this way).
public struct ListSpec: Equatable, Sendable {
    public static let maxRange = 120
    /// Template that gives a list (`"{{ events }}"`). Empty when `range` is used.
    public var items: String
    /// Repeats `item` this many times instead of reading `items`.
    public var range: Int?
    /// How many entries at most are shown.
    public var limit: Int
    public var spacing: Double?
    public var direction: ListDirection
    public var item: LayoutNode
    public init(items: String, range: Int? = nil, limit: Int = 10, spacing: Double? = nil,
                direction: ListDirection = .column, item: LayoutNode) {
        self.items = items; self.range = range; self.limit = limit; self.spacing = spacing
        self.direction = direction; self.item = item
    }
}

/// How a list lays its entries out: one under the other, side by side, or on top of each other.
public enum ListDirection: String, CaseIterable, Sendable { case column, row, layers }

public enum ImageFit: String, CaseIterable, Sendable { case fit, fill }

/// How a new picture replaces the old one when `path` changes.
public enum ImageTransition: String, CaseIterable, Sendable { case none, fade, slide, scale }

/// What makes an animated picture (a GIF) move. Without it the picture shows one frame and never moves.
public enum ImagePlay: String, CaseIterable, Sendable {
    /// Always still, on `frame`.
    case none
    /// Moves while the pointer is over it.
    case hover
    /// A click starts it, another click stops it.
    case click
}

/// A picture from a file inside the widget's folder.
public struct ImageSpec: Equatable, Sendable {
    /// Path relative to the widget file (may contain templates). Must stay inside the widget's folder.
    public var path: String
    public var fit: ImageFit
    public var radius: Double
    public var transition: ImageTransition
    /// Seconds the transition takes (ignored for `none`).
    public var duration: Double
    /// What makes an animated picture move (`none`: never).
    public var play: ImagePlay
    /// The frame an animated picture shows while it is still, counted from 1. Past the last one, the last.
    public var frame: Int
    public init(path: String, fit: ImageFit = .fit, radius: Double = 0,
                transition: ImageTransition = .fade, duration: Double = 0.6,
                play: ImagePlay = .none, frame: Int = 1) {
        self.path = path; self.fit = fit; self.radius = radius
        self.transition = transition; self.duration = duration
        self.play = play; self.frame = frame
    }
}

public struct TextSpec: Equatable, Sendable {
    /// Raw string, may contain `{{ }}` templates (resolved in milestone 3).
    public var value: String
    public var font: FontSpec
    public var color: ColorValue?
    public var lineLimit: Int?
    public init(value: String, font: FontSpec = FontSpec(), color: ColorValue? = nil, lineLimit: Int? = nil) {
        self.value = value
        self.font = font
        self.color = color
        self.lineLimit = lineLimit
    }
}

public struct IconSpec: Equatable, Sendable {
    /// SF Symbol name.
    public var name: String
    public var size: Double
    public var weight: FontWeight
    public var color: ColorValue?
    public init(name: String, size: Double = 16, weight: FontWeight = .regular, color: ColorValue? = nil) {
        self.name = name
        self.size = size
        self.weight = weight
        self.color = color
    }
}

public enum ShapeKind: String, CaseIterable, Sendable { case rect, circle, capsule }

/// A plain shape: a rectangle (with rounded corners if `radius` says so), a circle or a capsule.
/// It fills the room it is given, so set `width` and `height`.
public struct ShapeSpec: Equatable, Sendable {
    public var shape: ShapeKind
    /// Inside color. With neither `fill` nor `stroke`, the shape is filled with the primary color.
    public var fill: ColorValue?
    /// Outline color, drawn inside the shape's edge.
    public var stroke: ColorValue?
    public var lineWidth: Double
    /// Corner radius of a `rect`.
    public var radius: Double
    public init(shape: ShapeKind = .rect, fill: ColorValue? = nil, stroke: ColorValue? = nil,
                lineWidth: Double = 1, radius: Double = 0) {
        self.shape = shape; self.fill = fill; self.stroke = stroke; self.lineWidth = lineWidth; self.radius = radius
    }
}

/// The hand of a clock that a rotation follows.
public enum ClockHand: String, CaseIterable, Sendable { case hour, minute, second }

/// Turns a component around its center. Angles are in degrees, clockwise from the upright position.
///
/// The angle is either `angle` (a number or a template, so data can drive it) or `clock`: the engine
/// reads the time of the Mac itself and moves the component once a minute (once a second for `second`),
/// with no script. The turn does not change the room the component takes in the layout.
public struct RotationSpec: Equatable, Sendable {
    public var angle: String?
    public var clock: ClockHand?
    /// Time zone identifier (`Europe/Rome`) for `clock`; the Mac's own when `nil`.
    public var timezone: String?
    public init(angle: String? = nil, clock: ClockHand? = nil, timezone: String? = nil) {
        self.angle = angle; self.clock = clock; self.timezone = timezone
    }

    /// The angle of `hand` at `date`. Hour and minute hands include the smaller units, the second hand
    /// moves in whole seconds like the one of the system clock.
    public static func clockAngle(_ hand: ClockHand, at date: Date, in zone: TimeZone = .current) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.hour, .minute, .second], from: date)
        let h = Double((c.hour ?? 0) % 12), m = Double(c.minute ?? 0), s = Double(c.second ?? 0)
        switch hand {
        case .hour: return (h + m / 60 + s / 3600) * 30
        case .minute: return (m + s / 60) * 6
        case .second: return s * 6
        }
    }
}

public struct BarSpec: Equatable, Sendable {
    /// Raw string, may contain `{{ }}` templates.
    public var value: String
    public var max: Double
    public var height: Double
    public var color: ColorValue?
    public init(value: String, max: Double = 100, height: Double = 6, color: ColorValue? = nil) {
        self.value = value
        self.max = max
        self.height = height
        self.color = color
    }
}

// MARK: - Style

public struct Style: Equatable, Sendable {
    public var padding: Insets
    public var background: BackgroundSpec?
    public var width: Double?
    public var height: Double?
    public var opacity: Double
    /// A soft shadow behind whatever the component draws (the letters of a `text`, a picture, a background).
    public var shadow: ShadowSpec?
    /// Turns the component around its center.
    public var rotate: RotationSpec?
    /// A template: the component is left out of the layout (and takes no room) when it is not true.
    public var visible: String?
    public init(padding: Insets = .zero, background: BackgroundSpec? = nil,
                width: Double? = nil, height: Double? = nil, opacity: Double = 1, shadow: ShadowSpec? = nil,
                rotate: RotationSpec? = nil, visible: String? = nil) {
        self.shadow = shadow
        self.rotate = rotate
        self.visible = visible
        self.padding = padding
        self.background = background
        self.width = width
        self.height = height
        self.opacity = opacity
    }
}

public struct Insets: Equatable, Sendable {
    public var top: Double, leading: Double, bottom: Double, trailing: Double
    public static let zero = Insets(top: 0, leading: 0, bottom: 0, trailing: 0)
    public init(top: Double, leading: Double, bottom: Double, trailing: Double) {
        self.top = top; self.leading = leading; self.bottom = bottom; self.trailing = trailing
    }
    public init(all value: Double) { self.init(top: value, leading: value, bottom: value, trailing: value) }
}

public enum FontWeight: String, CaseIterable, Sendable {
    case ultraLight, thin, light, regular, medium, semibold, bold, heavy, black
}

public enum FontDesign: String, CaseIterable, Sendable { case `default`, rounded, monospaced, serif }

public struct FontSpec: Equatable, Sendable {
    public var size: Double
    public var weight: FontWeight
    /// `nil` means "use the global font design".
    public var design: FontDesign?
    public init(size: Double = 13, weight: FontWeight = .regular, design: FontDesign? = nil) {
        self.size = size; self.weight = weight; self.design = design
    }
}

/// Window materials, named after `NSVisualEffectView.Material`.
public enum BackgroundMaterial: String, CaseIterable, Sendable {
    case hudWindow, popover, menu, sidebar, headerView, sheet, windowBackground
    case titlebar, selection, contentBackground, underWindowBackground, underPageBackground, toolTip
    case fullScreenUI
}

public struct BackgroundSpec: Equatable, Sendable {
    public var material: BackgroundMaterial?
    public var color: ColorValue?
    /// Drawn on top of `material` and `color`; use translucent colors to let them show through.
    public var gradient: GradientSpec?
    public var radius: Double
    public init(material: BackgroundMaterial? = nil, color: ColorValue? = nil, gradient: GradientSpec? = nil, radius: Double = 0) {
        self.material = material; self.color = color; self.gradient = gradient; self.radius = radius
    }
}

/// Two or more colors blending along a line. `angle` is in degrees like CSS: 0 runs bottom to top,
/// 90 left to right, 180 (the default) top to bottom, 270 right to left.
public struct GradientSpec: Equatable, Sendable {
    public static let maxColors = 6
    public var colors: [ColorValue]
    public var angle: Double
    public init(colors: [ColorValue], angle: Double = 180) { self.colors = colors; self.angle = angle }

    /// Start and end of the gradient line as fractions of the box (0...1), reaching the edges or corners.
    public var unitPoints: (start: (x: Double, y: Double), end: (x: Double, y: Double)) {
        let radians = angle * .pi / 180
        var dx = sin(radians), dy = -cos(radians)
        let longest = max(abs(dx), abs(dy))
        if longest > 0 { dx /= longest; dy /= longest }
        return ((0.5 - dx / 2, 0.5 - dy / 2), (0.5 + dx / 2, 0.5 + dy / 2))
    }
}

extension ShadowSpec {
    /// How far the shadow reaches beyond the component on each side: about twice the blur radius,
    /// moved by the offset. (Nothing negative: a shadow pushed far to one side does not reach the other.)
    public var reach: Insets {
        let blur = 2 * radius
        return Insets(top: Swift.max(0, blur - y), leading: Swift.max(0, blur - x),
                      bottom: Swift.max(0, blur + y), trailing: Swift.max(0, blur + x))
    }
}

public struct ShadowSpec: Equatable, Sendable {
    public var color: ColorValue
    public var radius: Double
    public var x: Double
    public var y: Double
    /// A soft dark shadow just below: makes text readable on a busy wallpaper.
    public init(color: ColorValue = .fixed(.rgba(red: 0, green: 0, blue: 0, alpha: 0.5)),
                radius: Double = 4, x: Double = 0, y: Double = 1) {
        self.color = color; self.radius = radius; self.x = x; self.y = y
    }
}

// MARK: - Colors

/// A concrete color.
public enum FixedColor: Equatable, Sendable {
    case rgba(red: Double, green: Double, blue: Double, alpha: Double)
    case primary, secondary, accent

    /// Parses `#RRGGBB`, `#RRGGBBAA` or one of `primary`, `secondary`, `accent`, `white`, `black`, `clear`.
    public init?(_ string: String) {
        let s = string.trimmingCharacters(in: .whitespaces)
        switch s.lowercased() {
        case "primary": self = .primary
        case "secondary": self = .secondary
        case "accent": self = .accent
        case "white": self = .rgba(red: 1, green: 1, blue: 1, alpha: 1)
        case "black": self = .rgba(red: 0, green: 0, blue: 0, alpha: 1)
        case "clear": self = .rgba(red: 0, green: 0, blue: 0, alpha: 0)
        default:
            guard s.hasPrefix("#"), s.count == 7 || s.count == 9,
                  let value = UInt64(s.dropFirst(), radix: 16) else { return nil }
            let hasAlpha = s.count == 9
            let r = Double((value >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
            let g = Double((value >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
            let b = Double((value >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
            let a = hasAlpha ? Double(value & 0xFF) / 255 : 1
            self = .rgba(red: r, green: g, blue: b, alpha: a)
        }
    }
}

/// A color given in a widget file: either a fixed value, or a template resolved at render time.
public enum ColorValue: Equatable, Sendable {
    case fixed(FixedColor)
    case template(String)

    /// Resolves to a concrete color, expanding templates with `resolve`.
    public func resolved(using resolve: (String) -> String) -> FixedColor? {
        switch self {
        case .fixed(let c): return c
        case .template(let t): return FixedColor(resolve(t))
        }
    }
}

// MARK: - Buttons

/// What a button does when clicked. A closed set: there is no way to run an arbitrary command line.
public enum ButtonAction: Equatable, Sendable {
    /// Opens a web or mail address in the default app. May contain `{{ }}` templates.
    /// Only the schemes in ``ActionPolicy`` are opened.
    case openURL(String)
    /// Opens an app by name (`Calendar`) or bundle identifier (`com.apple.iCal`).
    case openApp(String)
    /// Opens a file or folder with its default app. `~` means the home folder.
    case openPath(String)
    /// Runs a script that lives in the widget's folder, then refreshes the widget's data.
    /// `args` are passed as separate arguments (never through a shell).
    case runScript(path: String, args: [String], timeout: TimeInterval)
    /// Runs the widget's data script now.
    case refresh

    /// The same action with templates (only `open_url` may have them) filled in by `resolve`.
    public func resolvingTemplates(_ resolve: (String) -> String) -> ButtonAction {
        if case .openURL(let raw) = self { return .openURL(resolve(raw)) }
        return self
    }
}

public enum ButtonLook: String, CaseIterable, Sendable {
    /// A soft rounded background behind the content.
    case filled
    /// Only the content; it dims when pressed.
    case plain
}

/// A clickable button.
public struct ButtonSpec: Equatable, Sendable {
    public var label: String?
    /// SF Symbol name (may contain templates).
    public var icon: String?
    /// Tooltip and the text VoiceOver reads. Required when the button has no `label`.
    public var help: String?
    public var size: Double
    public var color: ColorValue?
    public var look: ButtonLook
    public var action: ButtonAction
    /// Data values to change **at the moment of the click**, before the action finishes, so the widget
    /// reacts at once (`playing: "{{ !playing }}"`). The next real read of the data replaces them.
    /// Keys are top-level data names; values are literals or templates over the current data.
    public var optimistic: [String: String]

    public init(label: String? = nil, icon: String? = nil, help: String? = nil, size: Double = 13,
                color: ColorValue? = nil, look: ButtonLook = .filled, action: ButtonAction,
                optimistic: [String: String] = [:]) {
        self.label = label; self.icon = icon; self.help = help; self.size = size
        self.color = color; self.look = look; self.action = action; self.optimistic = optimistic
    }
}

/// A line of text the user types. On Return the text is handed to the widget and the field is emptied:
/// to a script, as its **last argument** (never through a shell), or into a web address that has a fixed
/// site (`https://example.com/?q={{ text }}`). A closed set, like buttons.
public struct FieldSpec: Equatable, Sendable {
    /// What is written where the text goes in a ``url``.
    public static let textToken = "{{ text }}"

    public var placeholder: String
    public var size: Double
    /// `filled` has a soft rounded background; `plain` is only the text, for a field inside a shape of its own.
    public var look: ButtonLook
    /// The widget's script that receives the text, then the widget's data is refreshed. Empty with a ``url``.
    public var script: String
    /// Arguments that come before the text.
    public var args: [String]
    public var timeout: TimeInterval
    /// An address opened with the text in place of ``textToken`` (percent-encoded), instead of a script.
    public var url: String?

    public init(placeholder: String = "Type here…", size: Double = 13, look: ButtonLook = .filled,
                script: String = "", args: [String] = [], timeout: TimeInterval = 10, url: String? = nil) {
        self.placeholder = placeholder; self.size = size; self.look = look; self.script = script
        self.args = args; self.timeout = timeout; self.url = url
    }

    /// What to carry out when `text` is submitted.
    public func invocation(for text: String) -> ButtonInvocation {
        if let url {
            let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
            let encoded = text.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            return ButtonInvocation(action: .openURL(url.replacingOccurrences(of: Self.textToken, with: encoded)))
        }
        return ButtonInvocation(action: .runScript(path: script, args: args + [text], timeout: timeout))
    }
}

/// A small shell: the user types a command and sees what it prints. The widget file says only where it starts
/// and how it looks: it has no way to fill in or start a command, and neither do scripts or their data.
public struct ConsoleSpec: Equatable, Sendable {
    /// The folder the shell starts in. `~` is the home folder; no templates.
    public var path: String
    /// How many lines of output are visible; the rest scrolls.
    public var rows: Int
    public var size: Double
    /// A command still running after this long is stopped.
    public var timeout: TimeInterval

    public init(path: String = "~", rows: Int = 10, size: Double = 12, timeout: TimeInterval = 60) {
        self.path = path; self.rows = rows; self.size = size; self.timeout = timeout
    }
}

/// A click, ready to carry out: the action plus the data changes to show right away.
public struct ButtonInvocation: Equatable, Sendable {
    public var action: ButtonAction
    public var optimistic: [String: TemplateValue]
    public init(action: ButtonAction, optimistic: [String: TemplateValue] = [:]) {
        self.action = action
        self.optimistic = optimistic
    }
}

/// Evaluates a button's `optimistic` values against the current data.
public enum OptimisticValue {
    /// A literal (`true`, `false`, a number, text) or a template evaluated against `data`.
    public static func evaluate(_ raw: String, in data: TemplateValue) -> TemplateValue {
        if raw.contains("{{"), let template = try? Template.parse(raw) { return template.value(in: data) }
        switch raw {
        case "true": return .bool(true)
        case "false": return .bool(false)
        case "null", "": return raw.isEmpty ? .string("") : .null
        default:
            if let n = Double(raw), n.isFinite { return .number(n) }
            return .string(raw)
        }
    }
}

extension LayoutNode {
    /// Every button in the tree.
    public var buttons: [ButtonSpec] {
        switch kind {
        case .button(let spec): return [spec]
        case .vstack(let s), .hstack(let s): return s.children.flatMap(\.buttons)
        case .zstack(let s): return s.children.flatMap(\.buttons)
        case .list(let s): return s.item.buttons
        default: return []
        }
    }

    /// Every text field in the tree.
    public var fields: [FieldSpec] {
        switch kind {
        case .field(let spec): return [spec]
        case .vstack(let s), .hstack(let s): return s.children.flatMap(\.fields)
        case .zstack(let s): return s.children.flatMap(\.fields)
        case .list(let s): return s.item.fields
        default: return []
        }
    }

    /// Every folder view in the tree.
    public var folders: [FolderSpec] {
        switch kind {
        case .folder(let spec): return [spec]
        case .vstack(let s), .hstack(let s): return s.children.flatMap(\.folders)
        case .zstack(let s): return s.children.flatMap(\.folders)
        case .list(let s): return s.item.folders
        default: return []
        }
    }

    /// Whether a picture in the tree reacts to the pointer (`play: hover` or `click`).
    public var hasPlayablePicture: Bool {
        switch kind {
        case .image(let spec): return spec.play != .none
        case .vstack(let s), .hstack(let s): return s.children.contains(where: \.hasPlayablePicture)
        case .zstack(let s): return s.children.contains(where: \.hasPlayablePicture)
        case .list(let s): return s.item.hasPlayablePicture
        default: return false
        }
    }

    /// Every console in the tree.
    public var consoles: [ConsoleSpec] {
        switch kind {
        case .console(let spec): return [spec]
        case .vstack(let s), .hstack(let s): return s.children.flatMap(\.consoles)
        case .zstack(let s): return s.children.flatMap(\.consoles)
        case .list(let s): return s.item.consoles
        default: return []
        }
    }

    /// Whether the widget needs the mouse (and the keyboard): a button, a text field, a folder, a console
    /// or a picture that moves when the pointer is on it.
    public var isInteractive: Bool { !buttons.isEmpty || !fields.isEmpty || !folders.isEmpty || !consoles.isEmpty || hasPlayablePicture }

    /// Whether the widget changes with the time of the Mac, with no data script: something turns with
    /// `rotate: { clock: … }`, or a template reads `mac.time`.
    public var followsTheClock: Bool { turnsWithTheClock || !macVariables.isEmpty }

    private var turnsWithTheClock: Bool {
        if style.rotate?.clock != nil { return true }
        switch kind {
        case .vstack(let s), .hstack(let s): return s.children.contains(where: \.turnsWithTheClock)
        case .zstack(let s): return s.children.contains(where: \.turnsWithTheClock)
        case .list(let s): return s.item.turnsWithTheClock
        default: return false
        }
    }

    /// Room a widget's window needs around the layout so no shadow is cut off at its edge.
    /// A shadow inside a component with enough `padding` needs nothing extra: the padding is subtracted.
    public var shadowMargins: Insets {
        var margins = style.shadow?.reach ?? .zero
        let inner: [LayoutNode]
        switch kind {
        case .vstack(let s), .hstack(let s): inner = s.children
        case .zstack(let s): inner = s.children
        case .list(let s): inner = [s.item]
        default: inner = []
        }
        for child in inner {
            let m = child.shadowMargins
            margins.top = Swift.max(margins.top, m.top - style.padding.top)
            margins.leading = Swift.max(margins.leading, m.leading - style.padding.leading)
            margins.bottom = Swift.max(margins.bottom, m.bottom - style.padding.bottom)
            margins.trailing = Swift.max(margins.trailing, m.trailing - style.padding.trailing)
        }
        return margins
    }

    /// The numbers the engine must remember between refreshes: every `sparkline` that has a `value`.
    public var sparklineSeries: [String: Int] {
        var series: [String: Int] = [:]
        func visit(_ node: LayoutNode) {
            switch node.kind {
            case .sparkline(let s):
                if let value = s.value { series[value] = Swift.max(series[value] ?? 0, s.points) }
            case .vstack(let s), .hstack(let s): s.children.forEach(visit)
            case .zstack(let s): s.children.forEach(visit)
            case .list(let s): visit(s.item)
            default: break
            }
        }
        visit(self)
        return series
    }
}
