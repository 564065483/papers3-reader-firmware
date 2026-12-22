import UIKit
import SwiftData

/// 所有照片、录音、手写都以文件形式保存在本机 App 的 Documents/Media 目录，
/// 在「文件」App 的「我的 iPhone › 暖暖日记」里也能看到。
enum MediaStore {
    static var folder: URL {
        let url = URL.documentsDirectory.appending(path: "Media", directoryHint: .isDirectory)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    static func url(_ name: String) -> URL {
        folder.appending(path: name)
    }

    /// 生成一个新的文件名和路径（尚未写入）。
    static func newFile(ext: String) -> (name: String, url: URL) {
        let name = UUID().uuidString + "." + ext
        return (name, url(name))
    }

    @discardableResult
    static func save(_ data: Data, ext: String) throws -> String {
        let file = newFile(ext: ext)
        try data.write(to: file.url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return file.name
    }

    static func delete(_ name: String) {
        guard !name.isEmpty else { return }
        try? FileManager.default.removeItem(at: url(name))
    }

    static func data(_ name: String) -> Data? {
        guard !name.isEmpty else { return nil }
        return try? Data(contentsOf: url(name))
    }

    static func image(_ name: String) -> UIImage? {
        guard !name.isEmpty else { return nil }
        return UIImage(contentsOfFile: url(name).path)
    }

    /// 保存照片：原图压到最长边 2048，同时生成 480 的缩略图。
    static func savePhoto(_ image: UIImage) throws -> (file: String, thumb: String) {
        let full = image.resized(maxSide: 2048)
        let thumb = image.resized(maxSide: 480)
        guard let fullData = full.jpegData(compressionQuality: 0.85),
              let thumbData = thumb.jpegData(compressionQuality: 0.8) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return (try save(fullData, ext: "jpg"), try save(thumbData, ext: "jpg"))
    }

    static func deleteEntry(_ entry: DiaryEntry, in context: ModelContext) {
        guard entry.modelContext != nil else { return } // 还没入库的草稿
        for a in entry.attachments ?? [] { a.deleteFiles() }
        context.delete(entry)
        try? context.save()
    }

    static func deleteAttachment(_ attachment: Attachment, in context: ModelContext) {
        attachment.deleteFiles()
        attachment.entry?.attachments?.removeAll { $0.id == attachment.id }
        context.delete(attachment)
        try? context.save()
    }
}

extension UIImage {
    func resized(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return self }
        let scale = maxSide / longest
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
