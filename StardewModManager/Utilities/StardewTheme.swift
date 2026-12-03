import SwiftUI
import CoreText

// MARK: - Font Registration

func registerStardewFonts() {
    guard let fontURL = Bundle.appBundle.url(forResource: "VT323-Regular", withExtension: "ttf") else {
        return
    }
    CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
}

// MARK: - Stardew Font

extension Font {
    static func stardew(size: CGFloat) -> Font {
        .custom("VT323", size: size)
    }
}

// MARK: - Theme Palette

/// Every theme-dependent color, resolved once per theme into stored properties.
/// Accessing a themed color (e.g. `Color.parchment`) no longer re-reads
/// UserDefaults or rebuilds a `Color` on every call: `Palette.current` hands back
/// a cached value and only rebuilds when the active theme changes.
struct Palette {
    // Sidebar tones
    let sidebarWood: Color
    let sidebarWoodLight: Color
    let sidebarWoodDark: Color
    let sidebarText: Color
    let sidebarSecondary: Color

    // Parchment backgrounds (warm sandy tones matching in-game UI)
    let parchment: Color
    let parchmentAlt: Color
    let parchmentHeader: Color

    // Frame borders (thick borders matching in-game panels)
    let frameBorder: Color
    let frameBorderDark: Color

    // Text
    let textDark: Color
    let textMedium: Color
    let textLight: Color
    let textMuted: Color

    // Accent
    let accentGold: Color
    let accentGoldBorder: Color
    let accentGoldDark: Color

    // Strong action text on paper and a dark fill for controls with white labels.
    let actionInk: Color
    let actionFill: Color

    // UI
    let toggleOff: Color
    let stardewDivider: Color

    // Table row backgrounds (warmer to match parchment)
    let rowEven: Color
    let rowOdd: Color
    let rowHover: Color
    let rowSelected: Color
    let tableHeader: Color

    // Card
    let cardBorder: Color

    // Blue text tuned for legibility on the current surface. See `Color.stardewBlue`
    // for the on-dark/background blue that stays the same across every theme.
    let stardewBlueText: Color
}

extension Palette {
    static let stardew = Palette(
        sidebarWood: Color(hex: 0x3D2C23),
        sidebarWoodLight: Color(hex: 0x6B4226),
        sidebarWoodDark: Color(hex: 0x3E2218),
        sidebarText: Color(hex: 0xFFF4DF),
        sidebarSecondary: Color(hex: 0xDECFB9),
        parchment: Color(hex: 0xFBF5E9),
        parchmentAlt: Color(hex: 0xF1E8D7),
        parchmentHeader: Color(hex: 0xF7EFDF),
        frameBorder: Color(hex: 0xAB9069),
        frameBorderDark: Color(hex: 0x876D4E),
        textDark: Color(hex: 0x302419),
        textMedium: Color(hex: 0x584635),
        textLight: Color(hex: 0x655444),
        textMuted: Color(hex: 0x6E5A45),
        accentGold: Color(hex: 0xE8D6AC),
        accentGoldBorder: Color(hex: 0xB69764),
        accentGoldDark: Color(hex: 0x795525),
        actionInk: Color(hex: 0x365E37),
        actionFill: Color(hex: 0x3F6138),
        toggleOff: Color(hex: 0x827564),
        stardewDivider: Color(hex: 0xCDBFA7),
        rowEven: Color(hex: 0xFCF7ED),
        rowOdd: Color(hex: 0xFAF4E7),
        rowHover: Color(hex: 0xF1E8D3),
        rowSelected: Color(hex: 0xDFE8CD),
        tableHeader: Color(hex: 0xF3EAD8),
        cardBorder: Color(hex: 0xCDBFA7),
        stardewBlueText: Color(hex: 0x2C5F8A)
    )

    static let pink = Palette(
        sidebarWood: Color(hex: 0x562D40),
        sidebarWoodLight: Color(hex: 0xB05A7E),
        sidebarWoodDark: Color(hex: 0x7A3555),
        sidebarText: Color(hex: 0xFFF4DF),
        sidebarSecondary: Color(hex: 0xDECFB9),
        parchment: Color(hex: 0xFFF6F6),
        parchmentAlt: Color(hex: 0xF4E5E8),
        parchmentHeader: Color(hex: 0xFAEDF0),
        frameBorder: Color(hex: 0xBE8CA0),
        frameBorderDark: Color(hex: 0x9E4A6A),
        textDark: Color(hex: 0x5C1A33),
        textMedium: Color(hex: 0x744055),
        textLight: Color(hex: 0x79485D),
        textMuted: Color(hex: 0x795063),
        accentGold: Color(hex: 0xF2A0B5),
        accentGoldBorder: Color(hex: 0xD47A95),
        accentGoldDark: Color(hex: 0xB85A7A),
        actionInk: Color(hex: 0x7E3A58),
        actionFill: Color(hex: 0x7A405A),
        toggleOff: Color(hex: 0x896A77),
        stardewDivider: Color(hex: 0xD1B4BF),
        rowEven: Color(hex: 0xFFFAFC),
        rowOdd: Color(hex: 0xFFF0F5),
        rowHover: Color(hex: 0xFFE4ED),
        rowSelected: Color(hex: 0xF3DBE6),
        tableHeader: Color(hex: 0xF5D0DE),
        cardBorder: Color(hex: 0xD5B6C0),
        stardewBlueText: Color(hex: 0x2C5F8A)
    )

    // Dark, warm-brown night theme. Body text (textDark/textMedium) clears 4.5:1
    // on every surface; the gold and sidebar labels use the VT323 pixel font at
    // large sizes and clear WCAG AA-large (3:1) on the dark wood and under the
    // cream button text.
    static let night = Palette(
        sidebarWood: Color(hex: 0x1F1610),
        sidebarWoodLight: Color(hex: 0x281C10),
        sidebarWoodDark: Color(hex: 0x130D07),
        sidebarText: Color(hex: 0xFFF4DF),
        sidebarSecondary: Color(hex: 0xDECFB9),
        parchment: Color(hex: 0x29251F),
        parchmentAlt: Color(hex: 0x322D26),
        parchmentHeader: Color(hex: 0x2C2821),
        frameBorder: Color(hex: 0x8A6A3C),
        frameBorderDark: Color(hex: 0x5A421F),
        textDark: Color(hex: 0xF2E4CC),
        textMedium: Color(hex: 0xD8C3A0),
        textLight: Color(hex: 0xD6C3A3),
        textMuted: Color(hex: 0xC5B192),
        accentGold: Color(hex: 0x8F6A30),
        accentGoldBorder: Color(hex: 0xB89050),
        accentGoldDark: Color(hex: 0xD9B878),
        actionInk: Color(hex: 0xB1D69A),
        actionFill: Color(hex: 0x466540),
        toggleOff: Color(hex: 0x776A59),
        stardewDivider: Color(hex: 0x645641),
        rowEven: Color(hex: 0x2D2923),
        rowOdd: Color(hex: 0x29251F),
        rowHover: Color(hex: 0x3A2C1C),
        rowSelected: Color(hex: 0x394532),
        tableHeader: Color(hex: 0x3D2E1F),
        cardBorder: Color(hex: 0x665947),
        stardewBlueText: Color(hex: 0x7EC8E3)
    )

    static let rainyValley = Palette(
        sidebarWood: Color(hex: 0x334859),
        sidebarWoodLight: Color(hex: 0x4C6272),
        sidebarWoodDark: Color(hex: 0x253947),
        sidebarText: Color(hex: 0xF5F8F6),
        sidebarSecondary: Color(hex: 0xD1DEDF),
        parchment: Color(hex: 0xF1F4F3),
        parchmentAlt: Color(hex: 0xE3EBEA),
        parchmentHeader: Color(hex: 0xEAF0EF),
        frameBorder: Color(hex: 0x8A9DA5),
        frameBorderDark: Color(hex: 0x5F7482),
        textDark: Color(hex: 0x243744),
        textMedium: Color(hex: 0x3F535F),
        textLight: Color(hex: 0x455B68),
        textMuted: Color(hex: 0x4A606A),
        accentGold: Color(hex: 0xCFDED3),
        accentGoldBorder: Color(hex: 0x8AA18F),
        accentGoldDark: Color(hex: 0x42624D),
        actionInk: Color(hex: 0x325B43),
        actionFill: Color(hex: 0x40634B),
        toggleOff: Color(hex: 0x75868E),
        stardewDivider: Color(hex: 0xB8C7C9),
        rowEven: Color(hex: 0xF6F8F7),
        rowOdd: Color(hex: 0xEFF3F2),
        rowHover: Color(hex: 0xE4ECE9),
        rowSelected: Color(hex: 0xD6E5D7),
        tableHeader: Color(hex: 0xDFE8E7),
        cardBorder: Color(hex: 0xB6C5C8),
        stardewBlueText: Color(hex: 0x325E7B)
    )

    /// Palette for the active theme, memoized so repeated color lookups during a
    /// render pass don't rebuild it. Rebuilds only when `AppTheme.current` differs
    /// from the last resolved theme.
    private static var cachedTheme: AppTheme?
    private static var cachedPalette = Palette.stardew

    static var current: Palette {
        let theme = AppTheme.current
        if theme != cachedTheme {
            switch theme {
            case .stardew: cachedPalette = .stardew
            case .pink: cachedPalette = .pink
            case .night: cachedPalette = .night
            case .rainyValley: cachedPalette = .rainyValley
            }
            cachedTheme = theme
        }
        return cachedPalette
    }
}

// MARK: - Stardew Colors

extension Color {
    // Themed roles delegate to the active palette (see `Palette`), preserving the
    // existing `Color.parchment` / `Color.textDark` / ... accessor API.
    static var sidebarWood: Color { Palette.current.sidebarWood }
    static var sidebarWoodLight: Color { Palette.current.sidebarWoodLight }
    static var sidebarWoodDark: Color { Palette.current.sidebarWoodDark }

    static var parchment: Color { Palette.current.parchment }
    static var parchmentAlt: Color { Palette.current.parchmentAlt }
    static var parchmentHeader: Color { Palette.current.parchmentHeader }

    static var frameBorder: Color { Palette.current.frameBorder }
    static var frameBorderDark: Color { Palette.current.frameBorderDark }

    static var textDark: Color { Palette.current.textDark }
    static var textMedium: Color { Palette.current.textMedium }
    static var textLight: Color { Palette.current.textLight }
    static var textMuted: Color { Palette.current.textMuted }

    static var accentGold: Color { Palette.current.accentGold }
    static var accentGoldBorder: Color { Palette.current.accentGoldBorder }
    static var accentGoldDark: Color { Palette.current.accentGoldDark }

    // Game colors (semantic, identical across themes)
    static let stardewGreen = Color(hex: 0x5D8A3C)
    static let stardewGreenDark = Color(hex: 0x4A7030)
    static let stardewPurple = Color(hex: 0x7B4FA2)
    static let stardewPurpleDark = Color(hex: 0x5C3A7A)
    static let stardewOrange = Color(hex: 0xE8891C)
    static let stardewOrangeDark = Color(hex: 0xC07018)
    static let stardewBlue = Color(hex: 0x7EC8E3)
    static let stardewRed = Color(hex: 0xC0392B)

    // Blue text tuned per theme: a dark blue for text on the light tan/pink
    // parchment, and the light 0x7EC8E3 blue on Night. Use `stardewBlue` for the
    // on-dark/background blue that stays constant across themes.
    static var stardewBlueText: Color { Palette.current.stardewBlueText }

    static var actionInk: Color { Palette.current.actionInk }
    static var actionFill: Color { Palette.current.actionFill }
    static var sidebarText: Color { Palette.current.sidebarText }
    static var sidebarSecondary: Color { Palette.current.sidebarSecondary }

    // UI
    static var toggleOff: Color { Palette.current.toggleOff }
    static var stardewDivider: Color { Palette.current.stardewDivider }

    // Table row backgrounds
    static var rowEven: Color { Palette.current.rowEven }
    static var rowOdd: Color { Palette.current.rowOdd }
    static var rowHover: Color { Palette.current.rowHover }
    static var rowSelected: Color { Palette.current.rowSelected }
    static var tableHeader: Color { Palette.current.tableHeader }

    // Card
    static var cardBorder: Color { Palette.current.cardBorder }

    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

struct StardewPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5)
        configuration.label
            .foregroundStyle(isEnabled ? Color.white : Color.textMuted)
            .padding(.horizontal, 10)
            .frame(minHeight: 24)
            .background {
                shape.fill(isEnabled ? Color.actionFill : Color.tableHeader)
                    .overlay {
                        if isEnabled && configuration.isPressed {
                            shape.fill(.black.opacity(0.16))
                        }
                    }
            }
            .contentShape(shape)
            .contentShape(.focusEffect, shape)
    }
}

// MARK: - Stardew Toggle Style

struct StardewToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: configuration.$isOn) {
            configuration.label
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .tint(Color.actionFill)
    }
}

// MARK: - Stardew Icon

enum StardewIconType {
    case chest
    case globe
    case arrowBox
    case gear
    case scroll
    case star
}

struct StardewIcon: View {
    let type: StardewIconType
    var size: CGFloat = 20

    var body: some View {
        Canvas { context, canvasSize in
            let s = canvasSize.width
            switch type {
            case .chest:
                drawChest(context: context, size: s)
            case .globe:
                drawGlobe(context: context, size: s)
            case .arrowBox:
                drawArrowBox(context: context, size: s)
            case .gear:
                drawGear(context: context, size: s)
            case .scroll:
                drawScroll(context: context, size: s)
            case .star:
                drawStar(context: context, size: s)
            }
        }
        .frame(width: size, height: size)
    }

    private func drawChest(context: GraphicsContext, size: CGFloat) {
        let s = size
        // Chest body
        let body = Path(roundedRect: CGRect(x: s * 0.05, y: s * 0.3, width: s * 0.9, height: s * 0.65), cornerRadius: s * 0.05)
        context.fill(body, with: .color(Color(hex: 0x8B5E3C)))
        context.stroke(body, with: .color(Color(hex: 0x5B3A21)), lineWidth: 1)
        // Lid
        let lid = Path(roundedRect: CGRect(x: s * 0.05, y: s * 0.05, width: s * 0.9, height: s * 0.35), cornerRadius: s * 0.05)
        context.fill(lid, with: .color(Color(hex: 0xA0724A)))
        context.stroke(lid, with: .color(Color(hex: 0x5B3A21)), lineWidth: 1)
        // Upper half lighter
        let upper = Path(CGRect(x: s * 0.05, y: s * 0.3, width: s * 0.9, height: s * 0.25))
        context.fill(upper, with: .color(Color(hex: 0xA0724A)))
        // Gold latch
        let latch = Path(roundedRect: CGRect(x: s * 0.38, y: s * 0.4, width: s * 0.24, height: s * 0.22), cornerRadius: s * 0.03)
        context.fill(latch, with: .color(Color(hex: 0xFFD700)))
        context.stroke(latch, with: .color(Color(hex: 0xB8860B)), lineWidth: 0.5)
    }

    private func drawGlobe(context: GraphicsContext, size: CGFloat) {
        let s = size
        let center = CGPoint(x: s / 2, y: s / 2)
        let r = s * 0.4
        // Globe circle
        let circle = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        context.fill(circle, with: .color(Color(hex: 0x4A90A0)))
        context.stroke(circle, with: .color(Color(hex: 0x2C5F6E)), lineWidth: 1.5)
        // Meridian
        let meridian = Path(ellipseIn: CGRect(x: center.x - r * 0.45, y: center.y - r, width: r * 0.9, height: r * 2))
        context.stroke(meridian, with: .color(Color(hex: 0x2C5F6E)), lineWidth: 0.8)
        // Equator
        var eq = Path()
        eq.move(to: CGPoint(x: center.x - r, y: center.y))
        eq.addLine(to: CGPoint(x: center.x + r, y: center.y))
        context.stroke(eq, with: .color(Color(hex: 0x2C5F6E)), lineWidth: 0.8)
        // Land masses (simplified green patches)
        let land1 = Path(ellipseIn: CGRect(x: s * 0.25, y: s * 0.25, width: s * 0.2, height: s * 0.15))
        context.fill(land1, with: .color(Color(hex: 0x5DAA5A)))
        let land2 = Path(ellipseIn: CGRect(x: s * 0.45, y: s * 0.5, width: s * 0.25, height: s * 0.15))
        context.fill(land2, with: .color(Color(hex: 0x5DAA5A)))
    }

    private func drawArrowBox(context: GraphicsContext, size: CGFloat) {
        let s = size
        // Box/crate
        let box = Path(roundedRect: CGRect(x: s * 0.1, y: s * 0.5, width: s * 0.8, height: s * 0.4), cornerRadius: s * 0.03)
        context.fill(box, with: .color(Color(hex: 0x8B5E3C)))
        context.stroke(box, with: .color(Color(hex: 0x5B3A21)), lineWidth: 1)
        // Inner darker area
        let inner = Path(CGRect(x: s * 0.2, y: s * 0.6, width: s * 0.6, height: s * 0.2))
        context.fill(inner, with: .color(Color(hex: 0x6B4226)))
        // Down arrow
        var arrow = Path()
        arrow.move(to: CGPoint(x: s * 0.5, y: s * 0.08))
        arrow.addLine(to: CGPoint(x: s * 0.5, y: s * 0.5))
        context.stroke(arrow, with: .color(Color(hex: 0xD4A96A)), lineWidth: 2)
        // Arrowhead
        var head = Path()
        head.move(to: CGPoint(x: s * 0.5, y: s * 0.52))
        head.addLine(to: CGPoint(x: s * 0.35, y: s * 0.38))
        head.move(to: CGPoint(x: s * 0.5, y: s * 0.52))
        head.addLine(to: CGPoint(x: s * 0.65, y: s * 0.38))
        context.stroke(head, with: .color(Color(hex: 0xD4A96A)), lineWidth: 2)
    }

    private func drawGear(context: GraphicsContext, size: CGFloat) {
        let s = size
        let center = CGPoint(x: s / 2, y: s / 2)
        // Outer gear body
        let outerCircle = Path(ellipseIn: CGRect(x: center.x - s * 0.3, y: center.y - s * 0.3, width: s * 0.6, height: s * 0.6))
        context.fill(outerCircle, with: .color(.stardewPurple))
        // Inner hole
        let innerCircle = Path(ellipseIn: CGRect(x: center.x - s * 0.12, y: center.y - s * 0.12, width: s * 0.24, height: s * 0.24))
        context.fill(innerCircle, with: .color(.stardewPurpleDark))
        // Teeth (4 cardinal + 4 diagonal)
        let toothSize = s * 0.16
        for angle in stride(from: 0.0, to: 360.0, by: 45.0) {
            let rad = angle * .pi / 180
            let tx = center.x + cos(rad) * s * 0.35 - toothSize / 2
            let ty = center.y + sin(rad) * s * 0.35 - toothSize / 2
            let tooth = Path(CGRect(x: tx, y: ty, width: toothSize, height: toothSize))
            context.fill(tooth, with: .color(.stardewPurple))
        }
    }

    private func drawScroll(context: GraphicsContext, size: CGFloat) {
        let s = size
        // Main scroll body
        let body = Path(roundedRect: CGRect(x: s * 0.15, y: s * 0.1, width: s * 0.7, height: s * 0.8), cornerRadius: s * 0.04)
        context.fill(body, with: .color(Color(hex: 0xE8A84C)))
        context.stroke(body, with: .color(.stardewOrangeDark), lineWidth: 1)
        // Curl top
        let topCurl = Path(ellipseIn: CGRect(x: s * 0.08, y: s * 0.02, width: s * 0.2, height: s * 0.2))
        context.fill(topCurl, with: .color(Color(hex: 0xE8A84C)))
        context.stroke(topCurl, with: .color(.stardewOrangeDark), lineWidth: 1)
        // Curl bottom
        let botCurl = Path(ellipseIn: CGRect(x: s * 0.08, y: s * 0.78, width: s * 0.2, height: s * 0.2))
        context.fill(botCurl, with: .color(Color(hex: 0xE8A84C)))
        context.stroke(botCurl, with: .color(.stardewOrangeDark), lineWidth: 1)
        // Text lines
        for i in 0..<3 {
            let y = s * (0.3 + CGFloat(i) * 0.18)
            let width = s * (0.45 - CGFloat(i) * 0.05)
            let line = Path(CGRect(x: s * 0.28, y: y, width: width, height: s * 0.06))
            context.fill(line, with: .color(Color(hex: 0xC07018).opacity(0.4)))
        }
    }

    private func drawStar(context: GraphicsContext, size: CGFloat) {
        let s = size
        let center = CGPoint(x: s / 2, y: s / 2)
        var star = Path()
        for i in 0..<5 {
            let outerAngle = (CGFloat(i) * 72 - 90) * .pi / 180
            let innerAngle = (CGFloat(i) * 72 + 36 - 90) * .pi / 180
            let outerPoint = CGPoint(x: center.x + cos(outerAngle) * s * 0.45, y: center.y + sin(outerAngle) * s * 0.45)
            let innerPoint = CGPoint(x: center.x + cos(innerAngle) * s * 0.2, y: center.y + sin(innerAngle) * s * 0.2)
            if i == 0 {
                star.move(to: outerPoint)
            } else {
                star.addLine(to: outerPoint)
            }
            star.addLine(to: innerPoint)
        }
        star.closeSubpath()
        context.fill(star, with: .color(Color(hex: 0xFFD700)))
        context.stroke(star, with: .color(Color(hex: 0xB8860B)), lineWidth: 0.5)
    }
}

// MARK: - Junimo Icon

struct JunimoIcon: View {
    let name: String
    var size: CGFloat = 20

    // Junimo PNGs cached by name so re-renders don't re-read them from disk. NSCache is
    // thread-safe and may evict under memory pressure (in which case it reloads on demand).
    private static let cache = NSCache<NSString, NSImage>()

    private static func image(named name: String) -> NSImage? {
        if let cached = cache.object(forKey: name as NSString) { return cached }
        guard let url = Bundle.appBundle.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }

    var body: some View {
        if let nsImage = Self.image(named: name) {
            Image(nsImage: nsImage)
                .renderingMode(.original)
                .resizable()
                .interpolation(.none)
                .frame(width: size, height: size)
        } else {
            Image(systemName: "play.fill")
                .font(.system(size: size * 0.7))
        }
    }
}

// MARK: - Stardew Segmented Picker

struct StardewSegmentedPicker<T: Hashable & Identifiable & CaseIterable>: View where T.AllCases: RandomAccessCollection {
    @Binding var selection: T
    let label: (T) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(T.allCases)) { item in
                Button {
                    selection = item
                } label: {
                    Text(label(item))
                        .font(.system(size: 12, weight: selection == item ? .semibold : .regular))
                        .lineLimit(1)
                        .padding(.horizontal, 9)
                        .frame(minHeight: 23)
                        .foregroundStyle(selection == item ? Color.white : Color.textMedium)
                        .background {
                            if selection == item {
                                RoundedRectangle(cornerRadius: 4).fill(Color.actionFill)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == item ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Color.parchment, in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Color.stardewDivider, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}
