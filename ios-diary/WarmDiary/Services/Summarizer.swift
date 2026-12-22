import Foundation
import NaturalLanguage

struct SummaryResult: Equatable {
    var title: String
    var summary: String
    var mood: Mood?
    var tags: [String]

    static let empty = SummaryResult(title: "", summary: "", mood: nil, tags: [])
}

/// 统一入口：开启 AI 总结且填了 Key 时用 Claude，否则（或失败时）用本机离线总结。
enum Summarizer {
    struct Outcome {
        var result: SummaryResult
        var usedAI: Bool
        var aiError: String?
    }

    static func summarize(_ text: String) async -> Outcome {
        let local = LocalSummarizer.summarize(text)
        guard Settings.aiEnabled, let key = Keychain.read(Settings.apiKeyAccount), !key.isEmpty,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return Outcome(result: local, usedAI: false, aiError: nil)
        }
        do {
            let ai = try await ClaudeSummarizer.summarize(text, apiKey: key)
            return Outcome(result: ai, usedAI: true, aiError: nil)
        } catch {
            return Outcome(result: local, usedAI: false, aiError: error.localizedDescription)
        }
    }
}

// MARK: - 本机离线总结（抽取式）

enum LocalSummarizer {
    private static let stopwords: Set<String> = [
        "的", "了", "是", "我", "你", "他", "她", "它", "们", "在", "和", "就", "都", "也", "很", "还", "有", "这", "那",
        "一个", "没有", "什么", "然后", "就是", "今天", "自己", "一下", "因为", "所以", "但是", "可以", "觉得", "现在",
        "我们", "他们", "你们", "不是", "还是", "已经", "这个", "那个", "一些", "时候", "其实", "感觉", "这样", "那样",
        "知道", "一点", "还有", "而且", "如果", "的话", "怎么", "这么", "那么", "比较", "非常", "特别", "真的", "一直",
        "嗯", "啊", "呢", "吧", "吗", "哦", "呀", "嘛", "哈", "对", "去", "来", "说", "要", "会", "想", "看", "到",
        "the", "and", "a", "an", "to", "of", "in", "is", "it", "that", "i", "was", "for", "on", "with", "so", "but",
        "my", "me", "we", "you", "they", "this", "be", "at", "have", "just", "really", "like", "today",
    ]

    private static let moodWords: [Mood: [String]] = [
        .happy: ["开心", "高兴", "快乐", "哈哈", "好吃", "喜欢", "顺利", "满足", "不错", "愉快", "happy", "glad", "fun"],
        .excited: ["激动", "兴奋", "期待", "太好了", "惊喜", "终于", "耶", "excited", "amazing"],
        .calm: ["平静", "安静", "放松", "舒服", "悠闲", "慢慢", "治愈", "calm", "relax", "peaceful"],
        .love: ["爱", "想念", "温暖", "拥抱", "家人", "幸福", "感动", "陪伴", "love", "miss", "warm"],
        .tired: ["累", "困", "疲惫", "加班", "熬夜", "忙", "没睡", "tired", "sleepy", "exhausted"],
        .sad: ["难过", "伤心", "哭", "失望", "孤单", "遗憾", "委屈", "低落", "sad", "lonely", "cry"],
        .angry: ["生气", "烦", "讨厌", "气死", "吵架", "愤怒", "无语", "angry", "annoyed", "mad"],
    ]

    static func summarize(_ raw: String) -> SummaryResult {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .empty }

        let language = NLLanguageRecognizer.dominantLanguage(for: text) ?? .simplifiedChinese
        let isCJK = [NLLanguage.simplifiedChinese, .traditionalChinese, .japanese].contains(language)

        let sentences = split(text, unit: .sentence, language: language)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        func keywords(_ s: String) -> [String] {
            split(s, unit: .word, language: language)
                .map { $0.lowercased() }
                .filter { w in
                    guard !stopwords.contains(w), w.rangeOfCharacter(from: .letters) != nil else { return false }
                    return isCJK ? w.count >= 2 : w.count >= 3
                }
        }

        var freq: [String: Int] = [:]
        for w in keywords(text) { freq[w, default: 0] += 1 }

        let keep: Int
        switch sentences.count {
        case 0...2: keep = sentences.count
        case 3...5: keep = 2
        default: keep = 3
        }

        // 逐句挑选：每挑一句，就降低其中关键词的权重，避免选出意思重复的句子。
        // 开头的句子和带心情词的句子略加分。
        var weight = freq.mapValues(Double.init)
        var chosen: Set<Int> = []
        while chosen.count < keep {
            var best: (index: Int, score: Double)?
            for (i, s) in sentences.enumerated() where !chosen.contains(i) {
                let words = Set(keywords(s))
                var score = words.reduce(0) { $0 + (weight[$1] ?? 0) } / sqrt(Double(words.count) + 1)
                if i == 0 { score += 0.6 }
                if guessMood(s) != nil { score += 0.5 }
                if score > (best?.score ?? -1) { best = (i, score) }
            }
            guard let best else { break }
            chosen.insert(best.index)
            for w in keywords(sentences[best.index]) { weight[w] = (weight[w] ?? 0) * 0.3 }
        }
        let picked = chosen.sorted().map { sentences[$0] }
        var summary = picked.joined(separator: isCJK ? "" : " ")
        if summary.isEmpty { summary = String(text.prefix(120)) }

        let tags = freq.filter { $0.value >= 1 }
            .sorted { ($0.value, $0.key.count, $0.key) > ($1.value, $1.key.count, $1.key) }
            .prefix(3)
            .map(\.key)

        let firstSentence = sentences.first ?? text
        let titleSource = firstSentence.trimmingCharacters(in: CharacterSet(charactersIn: "。！？!?.，,；; "))
        let title = titleSource.count <= 14 ? titleSource : String(titleSource.prefix(12)) + "…"

        return SummaryResult(title: title, summary: summary, mood: guessMood(text), tags: Array(tags))
    }

    static func guessMood(_ text: String) -> Mood? {
        var lower = text.lowercased()
        // 去掉否定说法和容易误判的词。
        for word in ["不开心", "不高兴", "不快乐", "不喜欢", "不顺利", "不累", "不困", "不舒服", "可爱", "爱好", "困难", "帮忙", "麻烦", "积累"] {
            lower = lower.replacingOccurrences(of: word, with: " ")
        }
        var best: (Mood, Int)?
        for mood in Mood.allCases {
            let words = moodWords[mood] ?? []
            let hits = words.reduce(0) { $0 + lower.components(separatedBy: $1).count - 1 }
            if hits > 0, hits > (best?.1 ?? 0) { best = (mood, hits) }
        }
        return best?.0
    }

    private static func split(_ text: String, unit: NLTokenUnit, language: NLLanguage) -> [String] {
        let tokenizer = NLTokenizer(unit: unit)
        tokenizer.string = text
        tokenizer.setLanguage(language)
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).map { String(text[$0]) }
    }
}

// MARK: - Claude 总结（可选，需要用户自己的 API Key）

enum ClaudeSummarizer {
    enum Failure: LocalizedError {
        case http(Int, String)
        case refused
        case badOutput

        var errorDescription: String? {
            switch self {
            case .http(let code, let message): return "AI 请求失败（\(code)）：\(message)"
            case .refused: return "AI 拒绝了这次总结"
            case .badOutput: return "AI 返回的内容无法解析"
            }
        }
    }

    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let model = "claude-opus-5-5"

    private static let system = """
    你是一个温柔的日记小助手。用户发来的是一段语音日记的转写文字，可能口语化、有重复或识别错误。
    请只根据这段文字输出：
    - title：不超过 12 个字的日记标题；
    - summary：用第一人称、温暖自然的中文写 2～4 句总结，保留关键事件、人物和感受，不要编造原文没有的内容；
    - mood：从给定选项中选最贴近的心情；
    - tags：1～3 个简短标签。
    如果原文是其他语言，title、summary 和 tags 用原文的语言。
    """

    private struct Output: Decodable {
        let title: String
        let summary: String
        let mood: String
        let tags: [String]
    }

    private struct Response: Decodable {
        struct Block: Decodable {
            let type: String
            let text: String?
        }
        let content: [Block]
        let stop_reason: String?
    }

    private struct APIError: Decodable {
        struct Detail: Decodable { let message: String }
        let error: Detail
    }

    static func summarize(_ transcript: String, apiKey: String) async throws -> SummaryResult {
        let moodProperty: [String: Any] = ["type": "string", "enum": Mood.allCases.map(\.rawValue)]
        let tagsProperty: [String: Any] = ["type": "array", "items": ["type": "string"]]
        let properties: [String: Any] = [
            "title": ["type": "string"],
            "summary": ["type": "string"],
            "mood": moodProperty,
            "tags": tagsProperty,
        ]
        let schema: [String: Any] = [
            "type": "object",
            "properties": properties,
            "required": ["title", "summary", "mood", "tags"],
            "additionalProperties": false,
        ]
        let format: [String: Any] = ["type": "json_schema", "schema": schema]
        let outputConfig: [String: Any] = ["effort": "low", "format": format]
        let message: [String: Any] = ["role": "user", "content": transcript]
        let body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            // 模型因安全策略拒答时，由服务端自动换用默认的后备模型重试。
            "fallbacks": "default",
            "output_config": outputConfig,
            "system": system,
            "messages": [message],
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let message = (try? JSONDecoder().decode(APIError.self, from: data))?.error.message ?? "未知错误"
            throw Failure.http(status, message)
        }

        let decoded = try JSONDecoder().decode(Response.self, from: data)
        if decoded.stop_reason == "refusal" { throw Failure.refused }
        let json = decoded.content.filter { $0.type == "text" }.compactMap(\.text).joined()
        guard let out = try? JSONDecoder().decode(Output.self, from: Data(json.utf8)) else {
            throw Failure.badOutput
        }
        return SummaryResult(
            title: out.title,
            summary: out.summary,
            mood: Mood(rawValue: out.mood),
            tags: Array(out.tags.prefix(3))
        )
    }
}
