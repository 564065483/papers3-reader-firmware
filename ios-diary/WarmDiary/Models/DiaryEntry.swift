import Foundation
import SwiftData

enum AttachmentKind: String, Codable {
    case photo, voice, drawing
}

extension PersistentModel {
    /// 已删除的对象不能再读取属性，否则 SwiftData 会直接崩溃；列表动画期间可能短暂遇到。
    var isAlive: Bool { modelContext != nil && !isDeleted }
}

@Model
final class DiaryEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var title: String = ""
    var body: String = ""
    var moodRaw: String = Mood.happy.rawValue
    var weatherRaw: String = Weather.sunny.rawValue
    var paperRaw: String = Paper.cream.rawValue
    var tags: [String] = []
    var isFavorite: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \Attachment.entry)
    var attachments: [Attachment]? = []

    init(date: Date = .now) {
        self.id = UUID()
        self.date = date
        self.createdAt = .now
        self.updatedAt = .now
    }

    var mood: Mood {
        get { Mood(rawValue: moodRaw) ?? .happy }
        set { moodRaw = newValue.rawValue }
    }

    var weather: Weather {
        get { Weather(rawValue: weatherRaw) ?? .sunny }
        set { weatherRaw = newValue.rawValue }
    }

    var paper: Paper {
        get { Paper(rawValue: paperRaw) ?? .cream }
        set { paperRaw = newValue.rawValue }
    }

    var sortedAttachments: [Attachment] {
        (attachments ?? []).filter(\.isAlive).sorted { $0.createdAt < $1.createdAt }
    }

    func media(_ kind: AttachmentKind) -> [Attachment] {
        sortedAttachments.filter { $0.kind == kind }
    }

    var isEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (attachments ?? []).isEmpty
    }

    /// 卡片预览文字：正文优先，其次是语音总结。
    var previewText: String {
        let b = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if !b.isEmpty { return b }
        return media(.voice).map(\.summary).first { !$0.isEmpty } ?? ""
    }

    var searchableText: String {
        ([title, body] + tags + (attachments ?? []).flatMap { [$0.transcript, $0.summary] }).joined(separator: " ")
    }

    var shareText: String {
        var lines: [String] = []
        lines.append("\(date.monthDay) · \(mood.name) · \(weather.name)")
        if !title.isEmpty { lines.append("【\(title)】") }
        if !body.isEmpty { lines.append(body) }
        for v in media(.voice) where !v.summary.isEmpty {
            lines.append("🎙 \(v.summary)")
        }
        if !tags.isEmpty { lines.append(tags.map { "#\($0)" }.joined(separator: " ")) }
        return lines.joined(separator: "\n")
    }
}

@Model
final class Attachment {
    var id: UUID = UUID()
    var kindRaw: String = AttachmentKind.photo.rawValue
    /// 媒体文件名（存放在 Documents/Media）。
    var fileName: String = ""
    /// 缩略图文件名（照片与手写）。
    var thumbName: String = ""
    var createdAt: Date = Date()
    var duration: Double = 0
    var transcript: String = ""
    var summary: String = ""
    var entry: DiaryEntry?

    init(kind: AttachmentKind, fileName: String, thumbName: String = "", duration: Double = 0) {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.fileName = fileName
        self.thumbName = thumbName
        self.duration = duration
        self.createdAt = .now
    }

    var kind: AttachmentKind {
        AttachmentKind(rawValue: kindRaw) ?? .photo
    }

    func deleteFiles() {
        MediaStore.delete(fileName)
        MediaStore.delete(thumbName)
    }
}
