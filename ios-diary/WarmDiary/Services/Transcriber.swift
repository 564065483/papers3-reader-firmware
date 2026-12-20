import Speech

/// 语音转文字。设备支持时强制使用本机离线识别，录音不会离开手机。
final class Transcriber {
    enum Failure: LocalizedError {
        case notAuthorized, unavailable
        var errorDescription: String? {
            switch self {
            case .notAuthorized: return "没有语音识别权限"
            case .unavailable: return "当前语言的语音识别不可用"
            }
        }
    }

    static let languages: [(id: String, name: String)] = [
        ("zh-CN", "普通话"),
        ("zh-HK", "粤语"),
        ("zh-TW", "國語"),
        ("en-US", "English"),
        ("ja-JP", "日本語"),
    ]

    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?

    static func requestAuthorization() async -> Bool {
        await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status == .authorized)
            }
        }
    }

    func transcribe(fileName: String, localeID: String) async throws -> String {
        guard await Transcriber.requestAuthorization() else { throw Failure.notAuthorized }
        guard let rec = SFSpeechRecognizer(locale: Locale(identifier: localeID)), rec.isAvailable else {
            throw Failure.unavailable
        }
        recognizer = rec

        let request = SFSpeechURLRecognitionRequest(url: MediaStore.url(fileName))
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        if rec.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        final class Progress {
            var finished = false
            var lastText = ""
        }
        let progress = Progress()

        return try await withCheckedThrowingContinuation { cont in
            task = rec.recognitionTask(with: request) { result, error in
                if progress.finished { return }
                if let result {
                    progress.lastText = result.bestTranscription.formattedString
                    if result.isFinal {
                        progress.finished = true
                        cont.resume(returning: progress.lastText)
                        return
                    }
                }
                if let error {
                    progress.finished = true
                    // 没识别到说话内容（code 1110）时返回空字符串，让用户自己补写。
                    if !progress.lastText.isEmpty {
                        cont.resume(returning: progress.lastText)
                    } else if (error as NSError).code == 1110 {
                        cont.resume(returning: "")
                    } else {
                        cont.resume(throwing: error)
                    }
                }
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
