import Foundation

class MiniMaxService {
    static let shared = MiniMaxService()
    
    private let baseURL = "https://api.moonshot.cn"
    
    // API Key 會從 UserDefaults 讀取，如果未有既就嘗試從 file 讀取
    private var apiKey: String {
        get {
            // 首先 check UserDefaults
            if let savedKey = UserDefaults.standard.string(forKey: "minimax_api_key"), !savedKey.isEmpty {
                return savedKey
            }
            
            // 如果 UserDefaults 冇，嘗試從 file 讀取 (只讀一次)
            if MiniMaxService.cachedAPIKey == nil {
                MiniMaxService.cachedAPIKey = loadAPIKeyFromBundle()
            }
            
            return MiniMaxService.cachedAPIKey ?? ""
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "minimax_api_key")
            MiniMaxService.cachedAPIKey = newValue // Cache 埋
        }
    }
    
    // Cache for file-loaded key
    private static var cachedAPIKey: String?
    
    private init() {
        // Init 既時候嘗試 load
        _ = apiKey
    }
    
    // 從 Bundle 讀取 API Key
    private func loadAPIKeyFromBundle() -> String? {
        guard let path = Bundle.main.path(forResource: "APIKey", ofType: "txt") else {
            print("APIKey.txt not found in bundle")
            return nil
        }
        
        do {
            let key = try String(contentsOfFile: path, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            print("Loaded API Key from bundle: \(key.prefix(10))...")
            return key
        } catch {
            print("Failed to load API Key: \(error)")
            return nil
        }
    }
    
    var isConfigured: Bool {
        !apiKey.isEmpty
    }
    
    func setAPIKey(_ key: String) {
        apiKey = key
    }
    
    func clearAPIKey() {
        UserDefaults.standard.removeObject(forKey: "minimax_api_key")
        MiniMaxService.cachedAPIKey = nil
    }
    
    // 性格分析
    func analyzePersonality(
        transcripts: [String],
        audioFeatures: [AudioFeaturesData],
        completion: @escaping (Result<PersonalityAnalysis, Error>) -> Void
    ) {
        guard isConfigured else {
            completion(.failure(NSError(domain: "MiniMax", code: 99, userInfo: [NSLocalizedDescriptionKey: "API Key 未設置"])))
            return
        }
        
        let combinedText = transcripts.joined(separator: "\n")
        
        let featuresText = audioFeatures.map { """
        - 語速: \($0.speechRate) WPM
        - 停頓比例: \($0.pauseRatio)
        - 音量變化: \($0.volumeVariation)
        - 音調變化: \($0.pitchVariation)
        - 說話時長: \($0.speakingDuration)秒
        """ }.joined(separator: "\n")
        
        let prompt = """
        你係一個專業既性格分析師。請根據以下既語音轉文字內容同音頻特徵，分析呢個人既性格特徵。

        ## 語音轉文字內容：
        \(combinedText)

        ## 音頻特徵：
        \(featuresText)

        請用廣東話回覆，並嚴格跟隨以下格式：

        外向性: [分數0-100]
        穩定性: [分數0-100]
        開放性: [分數0-100]
        親和性: [分數0-100]
        責任感: [分數0-100]

        整體評估:
        [呢度寫3-4句整體性格總結]

        重要：請務必响每個維度既分數前面寫上「外向性:」「穩定性:」「開放性:」「親和性:」「責任感:」呢啲關鍵詞，方便解析。
        """
        
        sendChatRequest(prompt: prompt) { [weak self] result in
            switch result {
            case .success(let response):
                let analysis = self?.parsePersonalityResponse(response) ?? PersonalityAnalysis(
                    extraversion: 50,
                    stability: 50,
                    openness: 50,
                    agreeableness: 50,
                    conscientiousness: 50,
                    summary: response,
                    timestamp: Date()
                )
                completion(.success(analysis))
                
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // 性格分析 (Async 版本)
    func analyzePersonalityAsync(
        transcripts: [String],
        audioFeatures: [AudioFeaturesData]
    ) async throws -> PersonalityAnalysis {
        return try await withCheckedThrowingContinuation { continuation in
            analyzePersonality(transcripts: transcripts, audioFeatures: audioFeatures) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    // 解析 AI 回覆
    private func parsePersonalityResponse(_ response: String) -> PersonalityAnalysis {
        // 嘗試從 AI 回覆中提取數值
        var extraversion = 50
        var stability = 50
        var openness = 50
        var agreeableness = 50
        var conscientiousness = 50
        
        // 解析外向性
        if let match = response.range(of: "外向性[^0-9]*(\\d+)", options: .regularExpression) {
            let numberPart = response[match].filter { $0.isNumber }
            if let value = Int(numberPart) {
                extraversion = min(100, max(0, value))
            }
        }
        
        // 解析穩定性
        if let match = response.range(of: "穩定性[^0-9]*(\\d+)", options: .regularExpression) {
            let numberPart = response[match].filter { $0.isNumber }
            if let value = Int(numberPart) {
                stability = min(100, max(0, value))
            }
        }
        
        // 解析開放性
        if let match = response.range(of: "開放性[^0-9]*(\\d+)", options: .regularExpression) {
            let numberPart = response[match].filter { $0.isNumber }
            if let value = Int(numberPart) {
                openness = min(100, max(0, value))
            }
        }
        
        // 解析親和性
        if let match = response.range(of: "親和性[^0-9]*(\\d+)", options: .regularExpression) {
            let numberPart = response[match].filter { $0.isNumber }
            if let value = Int(numberPart) {
                agreeableness = min(100, max(0, value))
            }
        }
        
        // 解析責任感
        if let match = response.range(of: "責任感[^0-9]*(\\d+)", options: .regularExpression) {
            let numberPart = response[match].filter { $0.isNumber }
            if let value = Int(numberPart) {
                conscientiousness = min(100, max(0, value))
            }
        }
        
        return PersonalityAnalysis(
            extraversion: extraversion,
            stability: stability,
            openness: openness,
            agreeableness: agreeableness,
            conscientiousness: conscientiousness,
            summary: response,
            timestamp: Date()
        )
    }
    
    // 發送聊天請求 (通用)
    func sendChatRequest(prompt: String, completion: @escaping (Result<String, Error>) -> Void) {
        guard isConfigured else {
            completion(.failure(NSError(domain: "MiniMax", code: 99, userInfo: [NSLocalizedDescriptionKey: "API Key 未設置"])))
            return
        }
        
        print("Sending request with API key: \(apiKey.prefix(10))...")
        
        // 使用 Kimi API
        guard let url = URL(string: "\(baseURL)/v1/chat/completions") else {
            completion(.failure(NSError(domain: "Kimi", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid URL"])))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        
        // Kimi model
        let body: [String: Any] = [
            "model": "moonshot-v1-8k",
            "messages": [
                ["role": "user", "content": prompt]
            ],
            "temperature": 0.7
        ]
        
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                if let error = error {
                    completion(.failure(error))
                    return
                }
                
                guard let data = data else {
                    completion(.failure(NSError(domain: "Kimi", code: 2, userInfo: [NSLocalizedDescriptionKey: "No data"])))
                    return
                }
                
                if let responseString = String(data: data, encoding: .utf8) {
                    print("Kimi Response: \(responseString)")
                    
                    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        // Check for error
                        if let errorObj = json["error"] as? [String: Any],
                           let message = errorObj["message"] as? String {
                            completion(.failure(NSError(domain: "Kimi", code: 3, userInfo: [NSLocalizedDescriptionKey: message])))
                            return
                        }
                        
                        // Success
                        if let choices = json["choices"] as? [[String: Any]],
                           let firstChoice = choices.first,
                           let message = firstChoice["message"] as? [String: Any],
                           let content = message["content"] as? String {
                            completion(.success(content))
                            return
                        }
                    }
                    
                    completion(.failure(NSError(domain: "Kimi", code: 4, userInfo: [NSLocalizedDescriptionKey: "Parse error: \(responseString)"])))
                } else {
                    completion(.failure(NSError(domain: "Kimi", code: 5, userInfo: [NSLocalizedDescriptionKey: "Cannot decode response"])))
                }
            }
        }.resume()
    }
}

// MARK: - 數據模型

struct PersonalityAnalysis: Codable {
    let extraversion: Int
    let stability: Int
    let openness: Int
    let agreeableness: Int
    let conscientiousness: Int
    let summary: String
    let timestamp: Date
    
    var overallScore: Int {
        (extraversion + stability + openness + agreeableness + conscientiousness) / 5
    }
}

struct EmotionAnalysis: Codable {
    let primaryEmotion: String
    let intensity: Int
    let reason: String
    let timestamp: Date
}
