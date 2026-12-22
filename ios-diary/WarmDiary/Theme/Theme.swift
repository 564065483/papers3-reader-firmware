import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

/// 温馨卡通配色：奶油底、可可色描边、糖果色点缀。
enum Theme {
    static let cream = Color(hex: 0xFFF6E9)
    static let paper = Color(hex: 0xFFFDF8)
    static let peach = Color(hex: 0xFFB38A)
    static let pink = Color(hex: 0xFF8FA3)
    static let butter = Color(hex: 0xFFD86B)
    static let mint = Color(hex: 0xA8E6CF)
    static let sky = Color(hex: 0x9AD0F5)
    static let lilac = Color(hex: 0xC9B6F2)
    static let bear = Color(hex: 0xE8B080)
    static let cocoa = Color(hex: 0x5B4033)
    static let cocoaSoft = Color(hex: 0x9C8173)

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// 贴纸风卡片：粗描边 + 实心错位阴影。
struct StickerCard: ViewModifier {
    var color: Color = Theme.paper
    var radius: CGFloat = 22
    var padding: CGFloat = 14
    var shadow: CGFloat = 4

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content
            .padding(padding)
            .background(shape.fill(color))
            .overlay(shape.stroke(Theme.cocoa, lineWidth: 2))
            .background(shape.fill(Theme.cocoa).offset(y: shadow))
            .padding(.bottom, shadow)
    }
}

extension View {
    func sticker(_ color: Color = Theme.paper, radius: CGFloat = 22, padding: CGFloat = 14, shadow: CGFloat = 4) -> some View {
        modifier(StickerCard(color: color, radius: radius, padding: padding, shadow: shadow))
    }
}

/// 按下时轻轻压扁的 Q 弹按钮。
struct BouncyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

/// 圆形图标按钮（卡通描边）。
struct RoundIcon: View {
    let systemName: String
    var color: Color = Theme.butter
    var size: CGFloat = 48

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.cocoa)
            .frame(width: size, height: size)
            .background(Circle().fill(color))
            .overlay(Circle().stroke(Theme.cocoa, lineWidth: 2))
            .background(Circle().fill(Theme.cocoa).offset(y: 3))
    }
}

/// 小胶囊标签。
struct Chip: View {
    let text: String
    var color: Color = Theme.mint

    var body: some View {
        Text(text)
            .font(Theme.font(13, .semibold))
            .foregroundStyle(Theme.cocoa)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(color))
            .overlay(Capsule().stroke(Theme.cocoa, lineWidth: 1.5))
    }
}

extension Date {
    var dayNumber: String { String(Calendar.current.component(.day, from: self)) }

    var weekdayShort: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "EEE"
        return f.string(from: self)
    }

    var monthDay: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEE"
        return f.string(from: self)
    }

    var yearMonth: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f.string(from: self)
    }

    var timeShort: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: self)
    }
}

func formatDuration(_ t: TimeInterval) -> String {
    let s = Int(t.rounded())
    return String(format: "%d:%02d", s / 60, s % 60)
}
