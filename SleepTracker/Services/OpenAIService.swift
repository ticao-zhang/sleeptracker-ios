import Foundation

@Observable
final class OpenAIService {
    var isLoading = false

    private let endpoint = "https://api.openai.com/v1/chat/completions"

    struct AIResult {
        let score: Int
        let summary: String           // one-line summary
        let actions: [String]         // 2–3 concrete actions
        let durationScore: Int        // 0–40
        let deepScore: Int            // 0–30
        let continuityScore: Int      // 0–30
    }

    func analyzeSleep(record: SleepRecord, goalMinutes: Double = 450) async throws -> AIResult {
        guard let apiKey = APIKeyStore.read(), !apiKey.isEmpty else {
            throw OpenAIError.noAPIKey
        }

        isLoading = true
        defer { isLoading = false }

        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HH:mm"
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"

        let userMessage = """
        {
          "date": "\(dateFormatter.string(from: record.date))",
          "totalSleepMinutes": \(Int(record.totalSleep)),
          "deepSleepMinutes": \(Int(record.deepSleep)),
          "remSleepMinutes": \(Int(record.remSleep)),
          "awakeCount": \(record.awakeCount),
          "bedTime": "\(timeFormatter.string(from: record.bedTime))",
          "wakeTime": "\(timeFormatter.string(from: record.wakeTime))",
          "goalMinutes": \(Int(goalMinutes))
        }
        """

        let systemPrompt = """
        你是一名睡眠健康习惯分析助手，不提供诊断或治疗建议。根据用户睡眠数据，严格按照以下 JSON 格式回复，不要有任何多余文字：

        {
          "score": <综合评分 1-100>,
          "summary": <一句话总结，20字以内，中文>,
          "actions": [<今晚可执行建议1，15字以内>, <建议2，15字以内>, <建议3，15字以内>],
          "durationScore": <时长得分 0-40，基于实际睡眠时长与目标的比值>,
          "deepScore": <深睡得分 0-30，深睡占比理想>20%>,
          "continuityScore": <连续性得分 0-30，醒来次数越少越高>
        }

        评分规则：
        - 总分 = durationScore + deepScore + continuityScore
        - 时长：实际/目标 >= 1 得满分40，每少10%扣4分
        - 深睡：把占比作为描述性信号，不推断疾病，也不要声称存在适用于所有人的理想比例
        - 连续性：0次醒来30分，每多醒1次扣6分，最低0分
        - summary 只说最主要的问题或优点
        - actions 必须具体可执行，今晚就能做到
        - 评分是非医疗的参考值；睡眠阶段来自设备估计，避免称其为临床测量
        """

        let requestBody: [String: Any] = [
            "model": "gpt-4o-mini",
            "response_format": ["type": "json_object"],
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userMessage]
            ]
        ]

        var request = URLRequest(url: URL(string: endpoint)!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: requestBody)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else { throw OpenAIError.invalidResponse }
        guard httpResponse.statusCode == 200 else {
            if let errorBody = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let error = errorBody["error"] as? [String: Any],
               let message = error["message"] as? String {
                throw OpenAIError.apiError(message)
            }
            throw OpenAIError.apiError("HTTP \(httpResponse.statusCode)")
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw OpenAIError.invalidResponse
        }

        return try parseResult(content)
    }

    private func parseResult(_ content: String) throws -> AIResult {
        let cleaned = content
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let data = cleaned.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw OpenAIError.parseError
        }

        let score        = json["score"] as? Int ?? 0
        let summary      = json["summary"] as? String ?? ""
        let actions      = json["actions"] as? [String] ?? []
        let durationScore    = json["durationScore"] as? Int ?? 0
        let deepScore        = json["deepScore"] as? Int ?? 0
        let continuityScore  = json["continuityScore"] as? Int ?? 0

        return AIResult(
            score: score,
            summary: summary,
            actions: actions,
            durationScore: durationScore,
            deepScore: deepScore,
            continuityScore: continuityScore
        )
    }
}

enum OpenAIError: LocalizedError {
    case noAPIKey, invalidResponse, apiError(String), parseError

    var errorDescription: String? {
        switch self {
        case .noAPIKey:            return "请在设置中填写 OpenAI API Key"
        case .invalidResponse:     return "AI 返回了无效响应"
        case .apiError(let msg):   return "API 错误：\(msg)"
        case .parseError:          return "解析 AI 响应失败"
        }
    }
}
