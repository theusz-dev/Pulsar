import AppKit
import SwiftUI

enum ThemeID: String, CaseIterable, Identifiable {
    case lima, gelo, liquido, nevoa, vacuo, netrunner, chuva

    var id: Self { self }

    var title: String {
        switch self {
        case .gelo: "Gelo"
        case .liquido: "Líquido"
        case .nevoa: "Névoa"
        case .lima: "Lima"
        case .vacuo: "Vácuo"
        case .netrunner: "Netrunner"
        case .chuva: "Chuva digital"
        }
    }

    /// Themes that have a light and a dark version and follow the chosen appearance.
    var isAdaptive: Bool {
        switch self {
        case .gelo, .liquido, .nevoa, .lima: true
        case .vacuo, .netrunner, .chuva: false
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "Automática"
        case .light: "Clara"
        case .dark: "Escura"
        }
    }
}

@MainActor
final class ThemeStore: ObservableObject {
    @Published var themeID: ThemeID {
        didSet { defaults.set(themeID.rawValue, forKey: Self.themeKey) }
    }
    @Published var appearance: AppearanceMode {
        didSet { defaults.set(appearance.rawValue, forKey: Self.appearanceKey) }
    }

    private static let themeKey = "theme"
    private static let appearanceKey = "appearance"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        themeID = defaults.string(forKey: Self.themeKey).flatMap(ThemeID.init(rawValue:)) ?? .lima
        appearance = defaults.string(forKey: Self.appearanceKey).flatMap(AppearanceMode.init(rawValue:)) ?? .system
    }

    /// The AppKit appearance windows should use. `nil` follows the system.
    var nsAppearance: NSAppearance? {
        guard themeID.isAdaptive else { return NSAppearance(named: .darkAqua) }
        switch appearance {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

struct Theme {
    enum Backdrop { case solid, glass }
    /// `ambient` darkens the window edges and lights the top, around the content.
    enum Decoration { case none, ambient, stars, rain, hud }
    enum Surface { case filled, glass, outlined, plain }
    enum Meter { case capsule, hairline, segmented, bracket }
    enum Typeface { case standard, condensed, mono }
    enum LabelCase { case sentence, upper, lower }
    /// How shapes, borders and controls are finished. `native` follows macOS:
    /// squircle corners, hairline borders lit from above, metrics grouped on one
    /// surface, color kept for alerts, and controls that answer the pointer.
    enum Finish { case standard, native }

    let id: ThemeID
    let isDark: Bool

    var backdrop: Backdrop = .solid
    var decoration: Decoration = .none
    /// Solid themes paint this. Glass themes lay it over the system material as a tint.
    let background: Color
    let text: Color
    let secondary: Color
    /// Numbers. Most themes use the text color.
    var value: Color? = nil
    let accent: Color
    let line: Color
    let surface: Color
    let surfaceBorder: Color
    /// Top edge of surface borders. The border fades from it down to `surfaceBorder`.
    var borderHighlight: Color? = nil
    let meterFill: Color
    let meterTrack: Color
    var cpu: Color? = nil
    var memory: Color? = nil
    var disk: Color? = nil
    var network: Color? = nil
    let normal: Color
    let warning: Color
    let critical: Color
    let buttonFill: Color
    let buttonText: Color
    var buttonBorder: Color = .clear
    var glow: Color? = nil

    var surfaceStyle: Surface = .filled
    var radius: CGFloat = 12
    /// `nil` draws capsule buttons.
    var buttonRadius: CGFloat? = 9
    var meter: Meter = .capsule
    var typeface: Typeface = .standard
    var labelTypeface: Typeface = .standard
    var displayWeight: Font.Weight = .semibold
    var labelCase: LabelCase = .sentence
    var labelPrefix = ""
    var labelTracking: CGFloat = 0
    var bracketButtons = false
    var finish: Finish = .standard

    var isNative: Bool { finish == .native }
    var corners: RoundedCornerStyle { isNative ? .continuous : .circular }
    var borderWidth: CGFloat { isNative ? 0.5 : 1 }

    var borderStyle: AnyShapeStyle {
        guard let borderHighlight else { return AnyShapeStyle(surfaceBorder) }
        return AnyShapeStyle(LinearGradient(colors: [borderHighlight, surfaceBorder], startPoint: .top, endPoint: .bottom))
    }

    var valueColor: Color { value ?? text }
    var cpuColor: Color { cpu ?? meterFill }
    var memoryColor: Color { memory ?? meterFill }
    var diskColor: Color { disk ?? meterFill }
    var networkColor: Color { network ?? accent }
    var colorScheme: ColorScheme { isDark ? .dark : .light }

    /// A rounded rectangle with the theme's corner curvature.
    func rounded(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: corners)
    }

    func font(_ size: CGFloat, _ weight: Font.Weight = .regular, face: Typeface? = nil) -> Font {
        switch face ?? typeface {
        case .standard: .system(size: size, weight: weight)
        case .condensed: .system(size: size, weight: weight).width(.condensed)
        case .mono: .system(size: size, weight: weight, design: .monospaced)
        }
    }

    func labelFont(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        font(size, weight, face: labelTypeface)
    }

    func label(_ text: String) -> String {
        let cased = switch labelCase {
        case .sentence: text
        case .upper: text.uppercased(with: Locale(identifier: "pt_BR"))
        case .lower: text.lowercased(with: Locale(identifier: "pt_BR"))
        }
        return labelPrefix + cased
    }

    func button(_ text: String) -> String {
        bracketButtons ? "[ \(text.uppercased(with: Locale(identifier: "pt_BR"))) ]" : text
    }

    func thermal(_ state: ProcessInfo.ThermalState?) -> Color {
        switch state {
        case .nominal: normal
        case .fair: warning
        case .serious, .critical: critical
        default: secondary
        }
    }
}

extension Theme {
    static func resolve(_ id: ThemeID, scheme: ColorScheme) -> Theme {
        let dark = scheme == .dark
        switch id {
        case .gelo: return dark ? geloDark : geloLight
        case .liquido: return dark ? liquidoDark : liquidoLight
        case .nevoa: return dark ? nevoaDark : nevoaLight
        case .lima: return dark ? limaDark : limaLight
        case .vacuo: return vacuo
        case .netrunner: return netrunner
        case .chuva: return chuva
        }
    }

    private static func hex(_ value: UInt32, _ opacity: Double = 1) -> Color {
        Color(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: opacity
        )
    }

    private static let red = hex(0xFF453A)

    // MARK: Nativo

    /// Follows the Meridian: graphite glass over a muted desktop, ice white for what
    /// matters, cool grays for the rest, and color only when something needs attention.
    static let geloDark = Theme(
        id: .gelo, isDark: true, backdrop: .glass, decoration: .ambient,
        background: hex(0x101215, 0.52), text: hex(0xF0F3F6), secondary: hex(0xB5BEC7, 0.82),
        accent: hex(0xF0F3F6), line: hex(0xFFFFFF, 0.10),
        surface: hex(0xFFFFFF, 0.06), surfaceBorder: hex(0xFFFFFF, 0.07), borderHighlight: hex(0xFFFFFF, 0.22),
        meterFill: hex(0xF0F3F6), meterTrack: hex(0xFFFFFF, 0.16),
        normal: hex(0xF0F3F6), warning: hex(0xFFB340), critical: hex(0xFF6961),
        buttonFill: hex(0xF0F3F6), buttonText: hex(0x101215),
        surfaceStyle: .filled, radius: 14, buttonRadius: nil, displayWeight: .light, finish: .native
    )

    static let geloLight = Theme(
        id: .gelo, isDark: false, backdrop: .glass, decoration: .ambient,
        background: hex(0xF0F3F6, 0.6), text: hex(0x101215), secondary: hex(0x56606A),
        accent: hex(0x101215), line: hex(0x000000, 0.08),
        surface: hex(0xFFFFFF, 0.55), surfaceBorder: hex(0x000000, 0.07), borderHighlight: hex(0xFFFFFF, 0.9),
        meterFill: hex(0x1C2026), meterTrack: hex(0x000000, 0.09),
        normal: hex(0x384049), warning: hex(0xB25000), critical: hex(0xD70015),
        buttonFill: hex(0x101215), buttonText: hex(0xF0F3F6),
        surfaceStyle: .filled, radius: 14, buttonRadius: nil, displayWeight: .light, finish: .native
    )

    // MARK: Minimalistas

    static let liquidoLight = Theme(
        id: .liquido, isDark: false, backdrop: .glass,
        background: hex(0xFAFAFA, 0.28), text: hex(0x0A0A0A), secondary: hex(0x0A0A0A, 0.62),
        accent: hex(0x0A0A0A), line: hex(0x000000, 0.10),
        surface: hex(0xFFFFFF, 0.34), surfaceBorder: hex(0xFFFFFF, 0.6),
        meterFill: hex(0x0A0A0A), meterTrack: hex(0x000000, 0.12),
        normal: hex(0x0A0A0A), warning: hex(0x0A0A0A), critical: red,
        buttonFill: hex(0x0A0A0A), buttonText: .white,
        surfaceStyle: .glass, radius: 18, buttonRadius: nil, displayWeight: .light
    )

    static let liquidoDark = Theme(
        id: .liquido, isDark: true, backdrop: .glass,
        background: hex(0x0E0E0E, 0.3), text: .white, secondary: hex(0xFFFFFF, 0.66),
        accent: .white, line: hex(0xFFFFFF, 0.12),
        surface: hex(0xFFFFFF, 0.07), surfaceBorder: hex(0xFFFFFF, 0.16),
        meterFill: .white, meterTrack: hex(0xFFFFFF, 0.16),
        normal: .white, warning: .white, critical: hex(0xFF6961),
        buttonFill: .white, buttonText: hex(0x0A0A0A),
        surfaceStyle: .glass, radius: 18, buttonRadius: nil, displayWeight: .light
    )

    static let nevoaLight = Theme(
        id: .nevoa, isDark: false, backdrop: .glass,
        background: hex(0xF6F6F7, 0.72), text: hex(0x1C1C1E), secondary: hex(0x5B5B60),
        accent: hex(0x1C1C1E), line: hex(0x000000, 0.08),
        surface: hex(0x000000, 0.04), surfaceBorder: hex(0x000000, 0.06),
        meterFill: hex(0x1C1C1E), meterTrack: hex(0x000000, 0.09),
        normal: hex(0x1C1C1E), warning: hex(0x1C1C1E), critical: red,
        buttonFill: hex(0x1C1C1E), buttonText: .white,
        surfaceStyle: .plain, radius: 12, displayWeight: .medium
    )

    static let nevoaDark = Theme(
        id: .nevoa, isDark: true, backdrop: .glass,
        background: hex(0x1E1E20, 0.62), text: hex(0xF5F5F7), secondary: hex(0xA1A1A6),
        accent: hex(0xF5F5F7), line: hex(0xFFFFFF, 0.10),
        surface: hex(0xFFFFFF, 0.05), surfaceBorder: hex(0xFFFFFF, 0.08),
        meterFill: hex(0xF5F5F7), meterTrack: hex(0xFFFFFF, 0.12),
        normal: hex(0xF5F5F7), warning: hex(0xF5F5F7), critical: hex(0xFF6961),
        buttonFill: hex(0xF5F5F7), buttonText: hex(0x1C1C1E),
        surfaceStyle: .plain, radius: 12, displayWeight: .medium
    )

    static let limaLight = Theme(
        id: .lima, isDark: false, backdrop: .glass,
        background: hex(0xF4F5F2, 0.74), text: hex(0x17181A), secondary: hex(0x55565A),
        accent: hex(0x3F6E0A), line: hex(0x000000, 0.08),
        surface: hex(0x000000, 0.04), surfaceBorder: hex(0x000000, 0.06),
        meterFill: hex(0x4D7C0F), meterTrack: hex(0x000000, 0.09),
        normal: hex(0x3F6212), warning: hex(0xB45309), critical: red,
        buttonFill: hex(0x1A1C16), buttonText: hex(0xD9F99D),
        surfaceStyle: .plain, radius: 12, displayWeight: .medium
    )

    static let limaDark = Theme(
        id: .lima, isDark: true, backdrop: .glass,
        background: hex(0x161714, 0.68), text: hex(0xF4F6EE), secondary: hex(0xA3A69C),
        accent: hex(0xBEF264), line: hex(0xFFFFFF, 0.10),
        surface: hex(0xFFFFFF, 0.05), surfaceBorder: hex(0xFFFFFF, 0.08),
        meterFill: hex(0xA3E635), meterTrack: hex(0xFFFFFF, 0.12),
        normal: hex(0xC8F27A), warning: hex(0xFBBF24), critical: hex(0xFF6961),
        buttonFill: hex(0xA3E635), buttonText: hex(0x1A2E05),
        surfaceStyle: .plain, radius: 12, displayWeight: .medium
    )

    // MARK: Espaço, cyberpunk e terminal

    static let vacuo = Theme(
        id: .vacuo, isDark: true, decoration: .stars,
        background: .black, text: hex(0xF5F5F7), secondary: hex(0x8E8E93),
        accent: hex(0x8E8E93), line: hex(0xFFFFFF, 0.14),
        surface: .clear, surfaceBorder: hex(0xFFFFFF, 0.14),
        meterFill: .white, meterTrack: hex(0xFFFFFF, 0.18),
        normal: hex(0xF5F5F7), warning: hex(0xF5F5F7), critical: hex(0xFF6961),
        buttonFill: .clear, buttonText: hex(0xF5F5F7), buttonBorder: hex(0xFFFFFF, 0.3),
        glow: hex(0xFFFFFF, 0.25),
        surfaceStyle: .plain, radius: 14, buttonRadius: nil, meter: .hairline,
        displayWeight: .ultraLight, labelCase: .upper, labelTracking: 1.6
    )

    static let netrunner = Theme(
        id: .netrunner, isDark: true, decoration: .hud,
        background: hex(0x0B0F13), text: hex(0xFF6A5C), secondary: hex(0xC9625A),
        value: hex(0x5DF2FF), accent: hex(0x5DF2FF), line: hex(0xFF6A5C, 0.35),
        surface: hex(0xFF6A5C, 0.04), surfaceBorder: hex(0xFF6A5C, 0.4),
        meterFill: hex(0xFF6A5C), meterTrack: hex(0xFF6A5C, 0.5),
        cpu: hex(0xFF6A5C), memory: hex(0x5DF2FF), disk: hex(0xFF6A5C), network: hex(0x5DF2FF),
        normal: hex(0x5DF2FF), warning: hex(0xFFB15C), critical: hex(0xFF3B5C),
        buttonFill: hex(0xFF6A5C, 0.08), buttonText: hex(0xFF6A5C), buttonBorder: hex(0xFF6A5C),
        surfaceStyle: .outlined, radius: 0, buttonRadius: 0, meter: .bracket,
        typeface: .condensed, labelTypeface: .mono, displayWeight: .semibold,
        labelCase: .upper, labelPrefix: "// ", labelTracking: 0.6, bracketButtons: false
    )

    static let chuva = Theme(
        id: .chuva, isDark: true, decoration: .rain,
        background: .black, text: hex(0x00FF41), secondary: hex(0x00B82F),
        value: hex(0xCCFFD8), accent: hex(0x00FF41), line: hex(0x00FF41, 0.3),
        surface: hex(0x000000, 0.88), surfaceBorder: hex(0x00FF41, 0.3),
        meterFill: hex(0x00FF41), meterTrack: hex(0x00FF41, 0.15),
        normal: hex(0x00FF41), warning: hex(0xCCFF00), critical: hex(0xFF3B30),
        buttonFill: .black, buttonText: hex(0x00FF41), buttonBorder: hex(0x00FF41),
        glow: hex(0x00FF41, 0.9),
        surfaceStyle: .outlined, radius: 0, buttonRadius: 0, meter: .segmented,
        typeface: .mono, labelTypeface: .mono, displayWeight: .regular,
        labelCase: .lower, labelPrefix: "> ", bracketButtons: true
    )
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.vacuo
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// Resolves the selected theme for the current color scheme and hands it to its content.
struct Themed<Content: View>: View {
    @ObservedObject var store: ThemeStore
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: Content

    var body: some View {
        let theme = Theme.resolve(store.themeID, scheme: scheme)
        content
            .environment(\.theme, theme)
            .environment(\.colorScheme, theme.colorScheme)
            .tint(theme.accent)
    }
}

// MARK: - Shared pieces

extension Shape {
    /// Fills a themed card surface and draws its border.
    @ViewBuilder
    func themedSurface(_ theme: Theme) -> some View {
        switch theme.surfaceStyle {
        case .glass:
            GlassShape(shape: self, theme: theme)
        case .filled, .outlined:
            fill(theme.surface).overlay(stroke(theme.borderStyle, lineWidth: theme.borderWidth))
        case .plain:
            Color.clear
        }
    }
}

private struct GlassShape<S: Shape>: View {
    let shape: S
    let theme: Theme

    var body: some View {
        if #available(macOS 26.0, *) {
            Color.clear.glassEffect(.regular.tint(theme.surface), in: shape)
        } else {
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(theme.surface))
                .overlay(shape.stroke(theme.surfaceBorder, lineWidth: 1))
        }
    }
}

/// Paints a theme's background: solid colors, decorations, or a tint over glass.
struct ThemeBackdrop: View {
    @Environment(\.theme) private var theme
    var behindWindow = false

    var body: some View {
        ZStack {
            switch theme.backdrop {
            case .solid:
                theme.background
            case .glass:
                if behindWindow {
                    VisualEffectBackground()
                }
                theme.background
            }
            switch theme.decoration {
            case .none: EmptyView()
            case .ambient:
                // Only windows get it: on a popover this small it reads as a smudge.
                if behindWindow { AmbientLight(isDark: theme.isDark) }
            case .stars: StarField()
            case .rain: DigitalRain(color: theme.text)
            case .hud: Scanlines(color: theme.text)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// Corner brackets drawn on the HUD theme.
struct HUDCorners: View {
    let color: Color
    var length: CGFloat = 16

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            Path { path in
                path.move(to: CGPoint(x: 0, y: length))
                path.addLine(to: .zero)
                path.addLine(to: CGPoint(x: length, y: 0))
                path.move(to: CGPoint(x: size.width - length, y: size.height))
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.addLine(to: CGPoint(x: size.width, y: size.height - length))
            }
            .stroke(color, lineWidth: 2)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Edges a little darker and a faint light at the top, so the cards seem to float
/// in a room instead of on a flat sheet.
private struct AmbientLight: View {
    let isDark: Bool

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                RadialGradient(
                    colors: [.white.opacity(isDark ? 0.07 : 0.35), .clear],
                    center: .top,
                    startRadius: 0,
                    endRadius: max(size.width * 0.55, 1)
                )
                RadialGradient(
                    colors: [.clear, .black.opacity(isDark ? 0.3 : 0.06)],
                    center: .center,
                    startRadius: min(size.width, size.height) * 0.3,
                    endRadius: max(size.width, size.height) * 0.8
                )
            }
        }
    }
}

private struct StarField: View {
    var body: some View {
        Canvas { context, size in
            var generator = SeededGenerator(seed: 0x5EED)
            let count = Int(size.width * size.height / 2_400)
            for _ in 0..<count {
                let x = Double.random(in: 0...size.width, using: &generator)
                let y = Double.random(in: 0...size.height, using: &generator)
                let radius = Double.random(in: 0.4...1.1, using: &generator)
                let opacity = Double.random(in: 0.25...0.9, using: &generator)
                let star = Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                context.fill(star, with: .color(.white.opacity(opacity)))
            }
        }
    }
}

private struct Scanlines: View {
    let color: Color

    var body: some View {
        Canvas { context, size in
            var y: CGFloat = 0
            while y < size.height {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(color.opacity(0.045)))
                y += 4
            }
        }
    }
}

/// Static columns of half-width katakana, brighter at the tip of each drop.
private struct DigitalRain: View {
    let color: Color
    private static let glyphs = Array("ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝ0123456789")

    var body: some View {
        Canvas { context, size in
            var generator = SeededGenerator(seed: 0xC0DE)
            let step: CGFloat = 15
            let columns = Int(size.width / 26)
            for column in 0..<columns {
                let x = CGFloat(column) * 26 + .random(in: 4...12, using: &generator)
                let start = CGFloat.random(in: -size.height * 0.6...size.height * 0.4, using: &generator)
                let length = Int.random(in: 8...26, using: &generator)
                let opacity = Double.random(in: 0.09...0.2, using: &generator)
                for row in 0..<length {
                    let y = start + CGFloat(row) * step
                    guard y > -step, y < size.height + step else { continue }
                    let glyph = String(Self.glyphs.randomElement(using: &generator)!)
                    let tip = row == length - 1
                    let text = Text(glyph)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(tip ? Color(red: 0.8, green: 1, blue: 0.85).opacity(0.5) : color.opacity(opacity))
                    context.draw(text, at: CGPoint(x: x, y: y))
                }
            }
        }
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
