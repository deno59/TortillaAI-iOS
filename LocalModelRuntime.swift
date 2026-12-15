import Foundation
import LlamaSwift

struct LocalChatMessage: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let role: String
    let content: String
    let timestamp: Date

    init(id: UUID = UUID(), role: String, content: String, timestamp: Date = Date()) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
    }
}

actor LocalModelRuntime {
    static let shared = LocalModelRuntime()

    private var backendInitialized = false
    private var loadedPath: String?
    private var model: OpaquePointer?

    func streamAnswer(
        modelPath: String,
        messages: [LocalChatMessage],
        temperature: Float = 0.7
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    try self.generateStream(
                        modelPath: modelPath,
                        messages: messages,
                        temperature: temperature,
                        onToken: { chunk in
                            continuation.yield(chunk)
                        }
                    )
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    func answer(modelPath: String, messages: [LocalChatMessage]) throws -> String {
        var result = ""
        try generateStream(modelPath: modelPath, messages: messages, temperature: 0.3) { chunk in
            result += chunk
        }
        let cleaned = result.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw RuntimeError.emptyResponse }
        return cleaned
    }

    private func generateStream(
        modelPath: String,
        messages: [LocalChatMessage],
        temperature: Float,
        onToken: @Sendable (String) -> Void
    ) throws {
        try loadModelIfNeeded(at: modelPath)
        guard let model else { throw RuntimeError.modelLoad }

        var contextParams = llama_context_default_params()
        contextParams.n_ctx = 2048
        contextParams.n_batch = 2048
        guard let context = llama_init_from_model(model, contextParams) else {
            throw RuntimeError.contextLoad
        }
        defer { llama_free(context) }

        var prompt = makePrompt(messages)
        guard let vocabulary = llama_model_get_vocab(model) else {
            throw RuntimeError.modelVocabulary
        }
        var promptTokens = try tokenize(prompt, with: vocabulary)
        let outputTokenLimit = 384
        let promptLimit = Int(contextParams.n_ctx) - outputTokenLimit
        if promptTokens.count > promptLimit {
            let lastUserMessage = messages.last(where: { $0.role == "user" })?.content ?? ""
            prompt = makeCompactPrompt(lastUserMessage)
            promptTokens = try tokenize(prompt, with: vocabulary)
        }
        guard promptTokens.count <= Int(contextParams.n_batch), promptTokens.count <= promptLimit else {
            throw RuntimeError.promptTooLong
        }

        var batch = llama_batch_init(Int32(contextParams.n_batch), 0, 1)
        defer { llama_batch_free(batch) }
        batch.n_tokens = Int32(promptTokens.count)
        for index in promptTokens.indices {
            let position = Int(index)
            batch.token[position] = promptTokens[index]
            batch.pos[position] = Int32(index)
            batch.n_seq_id[position] = 1
            if let sequenceIDs = batch.seq_id, let sequenceID = sequenceIDs[position] {
                sequenceID[0] = 0
            }
            batch.logits[position] = 0
        }
        batch.logits[Int(batch.n_tokens) - 1] = 1
        guard llama_decode(context, batch) == 0 else { throw RuntimeError.decode }

        var pendingBytes: [UInt8] = []
        var fullText = ""
        var emittedLength = 0
        var insideThinkBlock = false
        var nextPosition = batch.n_tokens
        let vocabularySize = Int(llama_vocab_n_tokens(vocabulary))

        for _ in 0..<outputTokenLimit {
            if Task.isCancelled { break }
            guard let logits = llama_get_logits_ith(context, batch.n_tokens - 1) else {
                throw RuntimeError.decode
            }
            var bestToken: llama_token = 0
            var bestLogit = logits[0]
            if vocabularySize > 1 {
                for index in 1..<vocabularySize where logits[index] > bestLogit {
                    bestLogit = logits[index]
                    bestToken = llama_token(index)
                }
            }
            if llama_vocab_is_eog(vocabulary, bestToken) { break }

            var piece = [CChar](repeating: 0, count: 64)
            var pieceLength = llama_token_to_piece(
                vocabulary, bestToken, &piece, Int32(piece.count), 0, false
            )
            if pieceLength < 0 {
                piece = [CChar](repeating: 0, count: Int(-pieceLength))
                pieceLength = llama_token_to_piece(
                    vocabulary, bestToken, &piece, Int32(piece.count), 0, false
                )
            }
            if pieceLength > 0 {
                pendingBytes.append(contentsOf: piece.prefix(Int(pieceLength)).map { UInt8(bitPattern: $0) })
                if let decoded = String(bytes: pendingBytes, encoding: .utf8) {
                    pendingBytes.removeAll(keepingCapacity: true)
                    fullText += decoded

                    let sanitized = fullText.replacingOccurrences(
                        of: "<think>[\\s\\S]*?</think>",
                        with: "",
                        options: .regularExpression
                    )
                    if sanitized.contains("<think>") {
                        insideThinkBlock = true
                    } else {
                        insideThinkBlock = false
                    }

                    if !insideThinkBlock {
                        let visible = sanitized.trimmingCharacters(in: CharacterSet(charactersIn: "\n\r"))
                        if visible.count > emittedLength {
                            let startIdx = visible.index(visible.startIndex, offsetBy: emittedLength)
                            let delta = String(visible[startIdx...])
                            emittedLength = visible.count
                            if !delta.isEmpty {
                                onToken(delta)
                            }
                        }
                    }
                }
            }

            batch.n_tokens = 1
            batch.token[0] = bestToken
            batch.pos[0] = nextPosition
            batch.n_seq_id[0] = 1
            if let sequenceIDs = batch.seq_id, let sequenceID = sequenceIDs[0] {
                sequenceID[0] = 0
            }
            batch.logits[0] = 1
            nextPosition += 1
            guard llama_decode(context, batch) == 0 else { throw RuntimeError.decode }
        }

        if emittedLength == 0 && !Task.isCancelled {
            throw RuntimeError.emptyResponse
        }
    }

    func unload(path: String) {
        guard loadedPath == path else { return }
        if let model { llama_model_free(model) }
        model = nil
        loadedPath = nil
    }

    private func loadModelIfNeeded(at path: String) throws {
        if loadedPath == path, model != nil { return }
        if let model { llama_model_free(model) }
        model = nil
        loadedPath = nil
        if !backendInitialized {
            llama_backend_init()
            backendInitialized = true
        }
        var parameters = llama_model_default_params()
        parameters.n_gpu_layers = 99
        guard let loaded = llama_model_load_from_file(path, parameters) else {
            throw RuntimeError.modelLoad
        }
        model = loaded
        loadedPath = path
    }

    private func makePrompt(_ messages: [LocalChatMessage]) -> String {
        let recent = Array(messages.suffix(10))
        let system = recent.first(where: { $0.role == "system" })?.content ??
            "Du bist TortillaAI, ein hilfreicher Assistent. Antworte auf Deutsch, wenn die Frage auf Deutsch gestellt ist. /no_think"
        var prompt = "<|im_start|>system\n\(system)\n/no_think<|im_end|>\n"
        for message in recent where message.role == "user" || message.role == "assistant" {
            prompt += "<|im_start|>\(message.role)\n\(message.content)<|im_end|>\n"
        }
        prompt += "<|im_start|>assistant\n"
        if prompt.count > 6_000 { prompt = String(prompt.suffix(6_000)) }
        return prompt
    }

    private func makeCompactPrompt(_ userText: String) -> String {
        let clippedText = String(userText.suffix(1_400))
        return "<|im_start|>system\nDu bist TortillaAI, ein hilfreicher Assistent. Antworte kurz und passend zur Sprache der Frage. /no_think<|im_end|>\n<|im_start|>user\n\(clippedText)<|im_end|>\n<|im_start|>assistant\n"
    }

    private func tokenize(_ prompt: String, with vocabulary: OpaquePointer) throws -> [llama_token] {
        let utf8Count = Int32(prompt.utf8.count)
        var tokens = [llama_token](repeating: 0, count: Int(utf8Count) + 2)
        var tokenCount = llama_tokenize(
            vocabulary, prompt, utf8Count, &tokens, Int32(tokens.count), true, true
        )
        if tokenCount < 0 && tokenCount != Int32.min {
            tokens = [llama_token](repeating: 0, count: Int(-tokenCount))
            tokenCount = llama_tokenize(
                vocabulary, prompt, utf8Count, &tokens, Int32(tokens.count), true, true
            )
        }
        guard tokenCount > 0 else { throw RuntimeError.tokenize }
        return Array(tokens.prefix(Int(tokenCount)))
    }

    private enum RuntimeError: LocalizedError {
        case modelLoad, modelVocabulary, contextLoad, tokenize, promptTooLong, decode, emptyResponse

        var errorDescription: String? {
            switch self {
            case .modelLoad: return "Das Modell konnte nicht geladen werden. Prüfe, ob die Datei vollständig heruntergeladen wurde."
            case .modelVocabulary: return "Das Vokabular des Modells konnte nicht geladen werden."
            case .contextLoad: return "Das Modell konnte auf diesem iPhone keinen Arbeitsspeicher reservieren. Schließe andere Apps oder nutze das kleinere Modell."
            case .tokenize: return "Die Nachricht konnte vom Modell nicht verarbeitet werden."
            case .promptTooLong: return "Der Chat ist zu lang für dieses lokale Modell. Starte einen neuen Chat."
            case .decode: return "Das Modell hat die Antwort unerwartet beendet."
            case .emptyResponse: return "Das Modell hat keinen Antworttext erzeugt."
            }
        }
    }
}
