import SwiftUI

// MARK: - 心情小脸（全部用矢量绘制，不依赖 emoji）

/// 小脸上需要描边的部分：眼睛、嘴巴、眉毛。坐标系为 100×100。
private struct FaceStrokes: Shape {
    let mood: Mood

    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = r.width / 100
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * s, y: r.minY + y * s) }
        func dot(_ x: CGFloat, _ y: CGFloat) { p.addEllipse(in: CGRect(x: r.minX + (x - 1) * s, y: r.minY + (y - 1) * s, width: 2 * s, height: 2 * s)) }
        func smile(_ y: CGFloat, width w: CGFloat, depth d: CGFloat) {
            p.move(to: pt(50 - w, y))
            p.addQuadCurve(to: pt(50 + w, y), control: pt(50, y + d))
        }

        switch mood {
        case .happy:
            dot(34, 42); dot(66, 42)
            smile(58, width: 15, depth: 16)
        case .excited:
            // ^ ^ 眯眼
            p.move(to: pt(26, 46)); p.addLine(to: pt(34, 37)); p.addLine(to: pt(42, 46))
            p.move(to: pt(58, 46)); p.addLine(to: pt(66, 37)); p.addLine(to: pt(74, 46))
        case .calm:
            p.move(to: pt(27, 42)); p.addQuadCurve(to: pt(41, 42), control: pt(34, 49))
            p.move(to: pt(59, 42)); p.addQuadCurve(to: pt(73, 42), control: pt(66, 49))
            smile(62, width: 9, depth: 7)
        case .love:
            smile(60, width: 13, depth: 14)
        case .tired:
            p.move(to: pt(27, 44)); p.addLine(to: pt(41, 44))
            p.move(to: pt(59, 44)); p.addLine(to: pt(73, 44))
            p.move(to: pt(40, 66))
            p.addCurve(to: pt(60, 66), control1: pt(45, 60), control2: pt(55, 72))
        case .sad:
            dot(34, 44); dot(66, 44)
            p.move(to: pt(26, 34)); p.addLine(to: pt(40, 30))
            p.move(to: pt(74, 34)); p.addLine(to: pt(60, 30))
            p.move(to: pt(38, 70)); p.addQuadCurve(to: pt(62, 70), control: pt(50, 58))
        case .angry:
            dot(35, 46); dot(65, 46)
            p.move(to: pt(25, 31)); p.addLine(to: pt(42, 38))
            p.move(to: pt(75, 31)); p.addLine(to: pt(58, 38))
            p.move(to: pt(38, 70)); p.addQuadCurve(to: pt(62, 70), control: pt(50, 61))
        }
        return p
    }
}

/// 小脸上需要填充的部分：张嘴、爱心眼、泪珠。
private struct FaceFills: Shape {
    let mood: Mood

    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = r.width / 100
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * s, y: r.minY + y * s) }
        func heart(_ cx: CGFloat, _ cy: CGFloat, _ k: CGFloat) {
            p.move(to: pt(cx, cy + 7 * k))
            p.addCurve(to: pt(cx - 8 * k, cy - 2 * k), control1: pt(cx - 3 * k, cy + 4 * k), control2: pt(cx - 8 * k, cy + 2 * k))
            p.addArc(center: pt(cx - 4 * k, cy - 3 * k), radius: 4 * k * s, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            p.addArc(center: pt(cx + 4 * k, cy - 3 * k), radius: 4 * k * s, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            p.addCurve(to: pt(cx, cy + 7 * k), control1: pt(cx + 8 * k, cy + 2 * k), control2: pt(cx + 3 * k, cy + 4 * k))
            p.closeSubpath()
        }

        switch mood {
        case .excited:
            p.move(to: pt(34, 58))
            p.addLine(to: pt(66, 58))
            p.addQuadCurve(to: pt(34, 58), control: pt(50, 84))
            p.closeSubpath()
        case .love:
            heart(34, 42, 1.1)
            heart(66, 42, 1.1)
        case .sad:
            p.move(to: pt(70, 52))
            p.addQuadCurve(to: pt(70, 64), control: pt(64, 61))
            p.addQuadCurve(to: pt(70, 52), control: pt(76, 61))
            p.closeSubpath()
        default:
            break
        }
        return p
    }
}

struct MoodFace: View {
    let mood: Mood
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().fill(mood.color)
            HStack(spacing: size * 0.4) {
                Capsule().fill(Theme.pink.opacity(0.55)).frame(width: size * 0.17, height: size * 0.09)
                Capsule().fill(Theme.pink.opacity(0.55)).frame(width: size * 0.17, height: size * 0.09)
            }
            .offset(y: size * 0.1)
            FaceFills(mood: mood).fill(mood == .love ? Color(hex: 0xE0485F) : (mood == .sad ? Theme.sky.opacity(0.9) : Theme.cocoa))
            FaceStrokes(mood: mood)
                .stroke(Theme.cocoa, style: StrokeStyle(lineWidth: max(1.4, size * 0.06), lineCap: .round, lineJoin: .round))
            Circle().stroke(Theme.cocoa, lineWidth: max(1.2, size * 0.05))
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(mood.name)
    }
}

// MARK: - 吉祥物小熊

struct BearMascot: View {
    var size: CGFloat = 90
    var sleepy: Bool = false
    var animated: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var swing = false

    var body: some View {
        let s = size
        let line = max(1.5, s * 0.035)
        ZStack {
            ear.offset(x: -s * 0.31, y: -s * 0.31)
            ear.offset(x: s * 0.31, y: -s * 0.31)
            Ellipse().fill(Theme.bear)
                .overlay(Ellipse().stroke(Theme.cocoa, lineWidth: line))
                .frame(width: s * 0.86, height: s * 0.78)
                .offset(y: s * 0.04)
            // 腮红
            HStack(spacing: s * 0.36) {
                Capsule().fill(Theme.pink.opacity(0.8)).frame(width: s * 0.13, height: s * 0.07)
                Capsule().fill(Theme.pink.opacity(0.8)).frame(width: s * 0.13, height: s * 0.07)
            }
            .offset(y: s * 0.13)
            // 眼睛
            BearEyes(sleepy: sleepy)
                .stroke(Theme.cocoa, style: StrokeStyle(lineWidth: s * 0.045, lineCap: .round))
                .frame(width: s, height: s)
            // 嘴套
            Ellipse().fill(Theme.cream)
                .overlay(Ellipse().stroke(Theme.cocoa, lineWidth: line))
                .frame(width: s * 0.3, height: s * 0.22)
                .offset(y: s * 0.2)
            Ellipse().fill(Theme.cocoa)
                .frame(width: s * 0.1, height: s * 0.065)
                .offset(y: s * 0.155)
            BearMouth()
                .stroke(Theme.cocoa, style: StrokeStyle(lineWidth: s * 0.03, lineCap: .round))
                .frame(width: s, height: s)
        }
        .frame(width: s, height: s)
        .rotationEffect(.degrees(animated && !reduceMotion ? (swing ? 5 : -5) : 0), anchor: .bottom)
        .onAppear {
            guard animated, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { swing = true }
        }
        .accessibilityHidden(true)
    }

    private var ear: some View {
        ZStack {
            Circle().fill(Theme.bear)
            Circle().stroke(Theme.cocoa, lineWidth: max(1.5, size * 0.035))
            Circle().fill(Theme.pink.opacity(0.75)).padding(size * 0.065)
        }
        .frame(width: size * 0.3, height: size * 0.3)
    }
}

private struct BearEyes: Shape {
    var sleepy: Bool
    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = r.width / 100
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * s, y: r.minY + y * s) }
        if sleepy {
            p.move(to: pt(28, 46)); p.addQuadCurve(to: pt(40, 46), control: pt(34, 51))
            p.move(to: pt(60, 46)); p.addQuadCurve(to: pt(72, 46), control: pt(66, 51))
        } else {
            p.move(to: pt(28, 47)); p.addQuadCurve(to: pt(40, 47), control: pt(34, 39))
            p.move(to: pt(60, 47)); p.addQuadCurve(to: pt(72, 47), control: pt(66, 39))
        }
        return p
    }
}

private struct BearMouth: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = r.width / 100
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * s, y: r.minY + y * s) }
        p.move(to: pt(50, 68))
        p.addLine(to: pt(50, 72))
        p.move(to: pt(44, 72)); p.addQuadCurve(to: pt(50, 72), control: pt(47, 76))
        p.addQuadCurve(to: pt(56, 72), control: pt(53, 76))
        return p
    }
}

// MARK: - 声波装饰

struct WaveBars: View {
    var levels: [Float]
    var color: Color = Theme.cocoa
    var count: Int = 28

    var body: some View {
        GeometryReader { geo in
            let values = normalized
            let w = geo.size.width / CGFloat(count)
            HStack(alignment: .center, spacing: w * 0.4) {
                ForEach(values.indices, id: \.self) { i in
                    Capsule()
                        .fill(color)
                        .frame(width: w * 0.6, height: max(4, geo.size.height * CGFloat(values[i])))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var normalized: [Float] {
        let tail = Array(levels.suffix(count))
        return Array(repeating: Float(0.08), count: max(0, count - tail.count)) + tail.map { max(0.08, $0) }
    }
}

/// 固定花纹的声波（用于已保存的语音卡片）。
struct StaticWave: View {
    var seed: Int
    var color: Color = Theme.cocoa
    var body: some View {
        WaveBars(levels: (0..<28).map { i in
            let x = Double(i) + Double(abs(seed % 97))
            let v = abs(sin(x * 0.55) * 0.6 + sin(x * 1.7) * 0.4)
            return Float(0.2 + v * 0.8)
        }, color: color)
    }
}
