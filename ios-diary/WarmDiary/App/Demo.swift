#if DEBUG
import SwiftUI
import SwiftData
import PencilKit

/// 只在调试版里存在：用启动参数 `-demoScreen <页面>` 填充示例数据并直接打开某一页，供自动截图用。
@MainActor
enum Demo {
    static var screen: String? { UserDefaults.standard.string(forKey: "demoScreen") }

    static let transcript = "今天下班以后和小雨去江边散步。风很舒服，天边的晚霞是粉红色的。我们在路边买了烤红薯，特别甜。小雨说她下个月要搬家了，我有点舍不得。不过我们约好每个周末都去江边散步。回家的路上我觉得很开心，也很温暖。"

    static func seedIfNeeded(_ context: ModelContext) {
        guard (try? context.fetchCount(FetchDescriptor<DiaryEntry>())) == 0 else { return }
        let samples: [(Int, String, String, Mood, Weather, Paper, [String])] = [
            (0, "江边的晚霞", "风很舒服，晚霞是粉红色的。烤红薯特别甜。", .love, .sunny, .cream, ["散步", "红薯"]),
            (1, "下雨天", "窝在家里看了一下午书，雨声很好听。", .calm, .rainy, .sky, ["看书"]),
            (2, "加班", "终于把方案交了，困。", .tired, .cloudy, .lilac, ["工作"]),
            (4, "学会做蛋挞", "第一次就成功了！", .excited, .sunny, .butter, ["烘焙"]),
            (7, "", "丢了一只手套，找了好久。", .sad, .windy, .mint, []),
        ]
        for (i, s) in samples.enumerated() {
            let date = Calendar.current.date(byAdding: .day, value: -s.0, to: .now) ?? .now
            let entry = DiaryEntry(date: date)
            entry.title = s.1
            entry.body = s.2
            entry.mood = s.3
            entry.weather = s.4
            entry.paper = s.5
            entry.tags = s.6
            entry.isFavorite = i == 0
            context.insert(entry)
            if i == 0 || i == 3 {
                for k in 0..<(i == 0 ? 2 : 1) {
                    if let saved = try? MediaStore.savePhoto(scenery(k + i)) {
                        add(Attachment(kind: .photo, fileName: saved.file, thumbName: saved.thumb), to: entry, context)
                    }
                }
            }
            if i == 0 {
                let voice = Attachment(kind: .voice, fileName: "demo.m4a", duration: 42)
                voice.transcript = transcript
                voice.summary = LocalSummarizer.summarize(transcript).summary
                add(voice, to: entry, context)
            }
            if i == 1, let png = doodle.image(from: CGRect(x: 0, y: 0, width: 300, height: 400), scale: 2).pngData(),
               let file = try? MediaStore.save(doodle.dataRepresentation(), ext: "drawing"),
               let thumb = try? MediaStore.save(png, ext: "png") {
                add(Attachment(kind: .drawing, fileName: file, thumbName: thumb), to: entry, context)
            }
        }
        try? context.save()
    }

    /// 实测录音、语音识别、总结和导出，结果写到 Documents/selftest.txt。
    static func selfTest(entries: [DiaryEntry]) async {
        var log: [String] = []
        func note(_ line: String) {
            log.append(line)
            try? log.joined(separator: "\n").write(to: URL.documentsDirectory.appending(path: "selftest.txt"), atomically: true, encoding: .utf8)
        }
        let s = LocalSummarizer.summarize(transcript)
        note("总结: \(s.title) | \(s.summary) | \(s.mood?.name ?? "-") | \(s.tags)")
        do {
            let md = try String(contentsOf: Exporter.markdown(entries), encoding: .utf8)
            note("导出: \(md.count) 字, \(entries.count) 篇")
        } catch { note("导出失败: \(error)") }
        let recorder = AudioRecorder()
        do {
            try recorder.start()
            try await Task.sleep(for: .seconds(2))
            if let r = recorder.stop() {
                note("录音: \(r.duration) 秒, \(MediaStore.data(r.fileName)?.count ?? 0) 字节, 音量采样 \(recorder.levels.count)")
                MediaStore.delete(r.fileName)
            }
        } catch { note("录音失败: \(error)") }
        if MediaStore.data("speech.wav") != nil {
            do { note("识别: " + (try await Transcriber().transcribe(fileName: "speech.wav", localeID: "zh-CN"))) }
            catch { note("识别失败: \(error)") }
        }
        note("完成")
    }

    private static func add(_ a: Attachment, to entry: DiaryEntry, _ context: ModelContext) {
        context.insert(a)
        entry.attachments?.append(a)
    }

    static func scenery(_ seed: Int) -> UIImage {
        let size = CGSize(width: 800, height: 600)
        let skies: [UIColor] = [UIColor(Theme.pink), UIColor(Theme.sky), UIColor(Theme.butter), UIColor(Theme.lilac)]
        return UIGraphicsImageRenderer(size: size).image { ctx in
            skies[seed % 4].setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor(Theme.cream).setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 520, y: 90, width: 150, height: 150))
            UIColor(Theme.mint).setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: -200, y: 380, width: 800, height: 500))
            UIColor(Theme.peach).setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 300, y: 430, width: 800, height: 500))
        }
    }

    static let doodle: PKDrawing = {
        func stroke(_ points: [CGPoint]) -> PKStroke {
            let p = points.enumerated().map { i, pt in
                PKStrokePoint(location: pt, timeOffset: Double(i) * 0.02, size: CGSize(width: 6, height: 6),
                              opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
            }
            return PKStroke(ink: PKInk(.pen, color: UIColor(Theme.cocoa)), path: PKStrokePath(controlPoints: p, creationDate: .now))
        }
        func arc(_ cx: Double, _ cy: Double, _ r: Double, _ a: Double, _ b: Double) -> [CGPoint] {
            (0...24).map { i in
                let t = a + (b - a) * Double(i) / 24
                return CGPoint(x: cx + r * cos(t), y: cy + r * sin(t))
            }
        }
        return PKDrawing(strokes: [
            stroke(arc(150, 200, 90, 0, 2 * .pi)),
            stroke(arc(85, 120, 28, 0, 2 * .pi)),
            stroke(arc(215, 120, 28, 0, 2 * .pi)),
            stroke(arc(118, 185, 12, .pi, 2 * .pi)),
            stroke(arc(182, 185, 12, .pi, 2 * .pi)),
            stroke(arc(150, 215, 30, 0.3, .pi - 0.3)),
        ])
    }()
}
#endif
