import SwiftUI

extension Color {
    init(hex: UInt32) { self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    static let amber = Color(hex: 0xFFB340)
    static let ember = Color(hex: 0x3A1608)     // text on amber
    static let soft = Color.white.opacity(0.84)
}

/// Repeatable colour for a name, so an app keeps its colour between screens.
func hue(_ name: String) -> Color {
    let all: [UInt32] = [0xE58A6A, 0xF08AC0, 0x63B3FF, 0xC79BFF, 0x9AA5FF, 0x8FD0E8, 0xFFD166, 0x7FE0D0, 0xFF9F7A, 0xB8C4E6]
    return Color(hex: all[name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % all.count])
}

struct Glow: View {
    let section: Section
    let done: Bool
    private var colors: [UInt32] {
        if done { return [0xB0621C, 0x7C3226, 0x2B1120] }
        switch section {
        case .overview: return [0xB94A28, 0x7A2436, 0x2B0F26]
        case .appData: return [0x14707C, 0x0D4259, 0x0A1F33]
        case .caches: return [0xA8456A, 0x6A2458, 0x260E2E]
        case .developer: return [0x5B46B8, 0x382A80, 0x17123C]
        case .map: return [0x2A56B0, 0x1B2F78, 0x10153A]
        case .more: return [0x4A6076, 0x2E4056, 0x141E2C]
        }
    }
    var body: some View {
        let c = colors
        return EllipticalGradient(stops: [.init(color: Color(hex: c[0]), location: 0), .init(color: Color(hex: c[1]), location: 0.5), .init(color: Color(hex: c[2]), location: 1)],
                           center: UnitPoint(x: 0.58, y: 0.42), startRadiusFraction: 0, endRadiusFraction: 0.85)
            .ignoresSafeArea()
    }
}

/// The app icon's lantern in glass and brass. `light` sits where the flame would be.
struct Lamp<Light: View>: View {
    var width: CGFloat = 300
    var lit = 1.0
    @ViewBuilder let light: Light

    var body: some View {
        let s = width / 360
        let metal = LinearGradient(stops: [.init(color: Color(hex: 0xFFF6E6), location: 0), .init(color: Color(hex: 0xF3C998), location: 0.45), .init(color: Color(hex: 0xA8593A), location: 1)], startPoint: .top, endPoint: .bottom)
        let post = LinearGradient(colors: [Color(hex: 0xFFEED6), Color(hex: 0xB8694A)], startPoint: .leading, endPoint: .trailing)
        ZStack {
            ZStack(alignment: .topLeading) {
                Ellipse().fill(.black.opacity(0.4)).frame(width: 300, height: 20).offset(x: 30, y: 418)
                Circle().trim(from: 0.5, to: 1).stroke(Color(hex: 0xF3C998), style: StrokeStyle(lineWidth: 22, lineCap: .round))
                    .frame(width: 128, height: 128).offset(x: 116, y: 24)
                RoundedRectangle(cornerRadius: 18)
                    .fill(RadialGradient(colors: [Color(hex: 0xFFD27A).opacity(0.8 * lit), Color(hex: 0xFF9A4A).opacity(0.42 * lit), .white.opacity(0.08)], center: .center, startRadius: 0, endRadius: 205))
                    .frame(width: 228, height: 312).offset(x: 66, y: 92)
                RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.15)).frame(width: 20, height: 236).offset(x: 96, y: 126)
                Rectangle().fill(post).frame(width: 22, height: 312).offset(x: 58, y: 96)
                Rectangle().fill(post).frame(width: 22, height: 312).offset(x: 280, y: 96)
                Capsule().fill(metal).frame(width: 316, height: 32).offset(x: 22, y: 80)
                Capsule().fill(metal).frame(width: 316, height: 34).offset(x: 22, y: 392)
            }
            .frame(width: 360, height: 440, alignment: .topLeading)
            .scaleEffect(s).frame(width: width, height: width * 440 / 360)
            .accessibilityHidden(true)
            light.offset(y: (252 - 220) * s)
        }
    }
}

struct OrbFace: View {
    var size: CGFloat
    var body: some View {
        Circle().fill(RadialGradient(colors: [Color(hex: 0xFFF7E0), Color(hex: 0xFFD070), Color(hex: 0xFF9F2E)], center: UnitPoint(x: 0.38, y: 0.28), startRadius: 0, endRadius: size * 0.75))
            .frame(width: size, height: size)
            .background(Circle().fill(Color(hex: 0xFFD282).opacity(0.22)).padding(-8))
            .shadow(color: Color(hex: 0xFFB046).opacity(0.6), radius: 34)
    }
}

/// The one main action on a screen.
struct Orb: View {
    let title: String
    var detail: String?
    var size: CGFloat = 104
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @State private var over = false

    var body: some View {
        Button(action: action) {
            ZStack {
                OrbFace(size: size)
                VStack(spacing: 1) {
                    Text(title).font(.system(size: size > 110 ? 21 : 18, weight: .bold))
                    if let detail { Text(detail).font(.system(size: 13, weight: .semibold)).monospacedDigit() }
                }.foregroundStyle(Color.ember)
            }.contentShape(Circle())
        }
        .buttonStyle(.plain).opacity(enabled ? 1 : 0.4).brightness(over && enabled ? 0.05 : 0)
        .onHover { over = $0 }
    }
}

extension View {
    /// Command-Delete. Mac keyboards send character 127 for Delete, but SwiftUI's `.delete` only matches 8, so listen for both.
    func commandDelete(_ action: @escaping () -> Void) -> some View {
        background {
            ForEach(["\u{8}", "\u{7f}"], id: \.self) { key in
                Button("", action: action).keyboardShortcut(KeyEquivalent(Character(key)), modifiers: .command)
            }.opacity(0).accessibilityHidden(true)
        }
    }
}

struct Pill: ButtonStyle {
    var strong = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .semibold)).padding(.horizontal, 18).frame(height: 36)
            .foregroundStyle(strong ? Color.ember : .white)
            .background(Capsule().fill(strong ? Color.amber : .black.opacity(0.32)))
            .contentShape(Capsule()).opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct Check: View {
    enum State { case on, some, off }
    let state: State
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                if state == .off { RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.6), lineWidth: 1.5) }
                else {
                    RoundedRectangle(cornerRadius: 6).fill(Color.amber)
                    Image(systemName: state == .on ? "checkmark" : "minus").font(.system(size: 12, weight: .heavy)).foregroundStyle(Color.ember)
                }
            }.frame(width: 22, height: 22).padding(6).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Select \(label)").accessibilityValue(state == .on ? "selected" : state == .some ? "partly selected" : "not selected")
    }
}

/// The app's real icon when it is installed, otherwise its first letter.
struct AppBadge: View {
    let name: String
    var size: CGFloat = 36
    private static let folders = ["Code": "Visual Studio Code", "Google": "Google Chrome", "BraveSoftware": "Brave Browser", "stremio-server": "Stremio"]
    var body: some View {
        let path = "/Applications/\(Self.folders[name] ?? name).app"
        if FileManager.default.fileExists(atPath: path) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: size, height: size)
        } else {
            RoundedRectangle(cornerRadius: size * 0.28).fill(LinearGradient(colors: [.white, hue(name)], startPoint: .topLeading, endPoint: .center))
                .frame(width: size, height: size)
                .overlay(Text(name.replacingOccurrences(of: "com.apple.", with: "").prefix(1).uppercased()).font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(.black.opacity(0.75)))
        }
    }
}

struct Bubble { var x: CGFloat, y: CGFloat, r: CGFloat }

/// Places circles whose area follows `values` (largest first) without overlaps, near the middle.
/// ponytail: tries every point on an 8 pt grid. Fine for ~15 bubbles, use a front-chain packer for hundreds.
func pack(_ values: [Double], in size: CGSize) -> [Bubble] {
    let sum = values.reduce(0, +)
    guard sum > 0, size.width > 100, size.height > 100 else { return [] }
    var unit = sqrt(size.width * size.height * 0.55 / (.pi * sum))
    for _ in 0..<40 {
        var out: [Bubble] = []
        for v in values {
            let r = max(20, sqrt(v) * unit)
            var best: (Double, Bubble)?
            for x in stride(from: r + 1, to: size.width - r, by: 8) {
                for y in stride(from: r + 1, to: size.height - r, by: 8) {
                    let dx = (x - size.width / 2) * size.height / size.width, dy = y - size.height / 2, far = dx * dx + dy * dy
                    if let b = best, b.0 <= far { continue }
                    if out.allSatisfy({ hypot(x - $0.x, y - $0.y) >= r + $0.r + 6 }) { best = (far, Bubble(x: x, y: y, r: r)) }
                }
            }
            guard let b = best else { break }
            out.append(b.1)
        }
        if out.count == values.count { return out }
        unit *= 0.93
    }
    return []
}
