import Foundation

/// Builds the client for a model ID. Split out of the app delegate so headless
/// entry points — the tool-generation eval, and anything else that needs a
/// backend without a running UI — pick the same client the app would, instead
/// of a second copy of this switch that drifts.
enum LLMBackendFactory {
    static let ollamaBaseURL = URL(string: "http://127.0.0.1:11434")!

    static func backend(for modelID: String) -> any LLMBackend {
        backend(for: LLMModel.option(id: modelID))
    }

    static func backend(for model: LLMModel) -> any LLMBackend {
        switch model.backend {
        case .ollama:
            return OllamaClient(baseURL: ollamaBaseURL, model: model.apiModelID)
        case .cloud(let provider):
            switch provider {
            case .openAICodex:
                return OpenAICodexClient(apiModelID: model.apiModelID)
            case .anthropicClaudeCode:
                return ClaudeCLIClient(model: model.apiModelID)
            case .antigravity:
                return AntigravityClient(model: model.apiModelID)
            case .openCode:
                return OpenCodeClient(model: "opencode/\(model.apiModelID)")
            case .openAI, .anthropic, .gemini, .openRouter:
                let key = KeychainStore.apiKey(for: provider) ?? ""
                return OpenAIChatClient(provider: provider, apiKey: key, model: model.apiModelID)
            }
        }
    }
}
