import SwiftUI

enum Mood: String, CaseIterable, Codable, Identifiable {
    case happy, excited, calm, love, tired, sad, angry

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .happy: return Theme.butter
        case .excited: return Theme.peach
        case .calm: return Theme.mint
        case .love: return Theme.pink
        case .tired: return Theme.lilac
        case .sad: return Theme.sky
        case .angry: return Color(hex: 0xFF8A7A)
        }
    }

    /// 仅用于无障碍朗读和导出，界面上不显示。
    var name: String {
        switch self {
        case .happy: return "开心"
        case .excited: return "兴奋"
        case .calm: return "平静"
        case .love: return "幸福"
        case .tired: return "疲惫"
        case .sad: return "难过"
        case .angry: return "生气"
        }
    }
}

enum Weather: String, CaseIterable, Codable, Identifiable {
    case sunny, cloudy, rainy, snowy, windy

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .sunny: return "sun.max.fill"
        case .cloudy: return "cloud.sun.fill"
        case .rainy: return "cloud.rain.fill"
        case .snowy: return "snowflake"
        case .windy: return "wind"
        }
    }

    var name: String {
        switch self {
        case .sunny: return "晴"
        case .cloudy: return "多云"
        case .rainy: return "雨"
        case .snowy: return "雪"
        case .windy: return "风"
        }
    }
}

/// 日记纸张颜色。
enum Paper: String, CaseIterable, Codable, Identifiable {
    case cream, pink, mint, sky, butter, lilac

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .cream: return Theme.paper
        case .pink: return Color(hex: 0xFFE4EA)
        case .mint: return Color(hex: 0xE3F7EE)
        case .sky: return Color(hex: 0xE2F1FC)
        case .butter: return Color(hex: 0xFFF3C9)
        case .lilac: return Color(hex: 0xEFE8FC)
        }
    }
}

/// 手写纸样式。
enum SheetStyle: String, CaseIterable, Identifiable {
    case blank, lines, grid, dots
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .blank: return "square"
        case .lines: return "line.3.horizontal"
        case .grid: return "grid"
        case .dots: return "circle.grid.3x3"
        }
    }
}
