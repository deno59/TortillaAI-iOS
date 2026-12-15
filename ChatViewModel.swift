import AVFoundation
import Combine
import Speech
import SwiftUI

enum AssistantMode: String, CaseIterable, Identifiable, Codable {
    case chat
    case code
    case security

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chat: return "Chat"
        case .code: return "Code"
        case .security: return "Security"
        }
    }

    var icon: String {
        switch self {
        case .chat: return "bubble.left.and.text.bubble.right"
        case .code: return "terminal"
        case .security: return "lock.shield"
        }
    }

    var accentColor: Color {
        switch self {
        case .chat: return Color(red: 0.95, green: 0.95, blue: 0.96)
        case .code: return Color(red: 0.68, green: 0.82, blue: 0.98)
        case .security: return Color(red: 0.58, green: 0.86, blue: 0.68)
        }
    }

    var heading: String {
        switch self {
        case .chat: return "Worüber sollen wir reden?"
        case .code: return "Was setzen wir als Nächstes um?"
        case .security: return "Defensiv denken, sauber sichern."
        }
    }

    var subtitle: String {
        switch self {
        case .chat: return "Läuft komplett lokal auf deinem iPhone. Klar, direkt und ohne Cloud."
        case .code: return "Swift, Python, Shell oder Architektur – präzise Antworten mit klarem Code."
        case .security: return "Härtung, Log-Analyse und sichere Lab-Setups im defensiven Kontext."
        }
    }

    var suggestions: [(title: String, prompt: String)] {
        switch self {
        case .chat:
            return [
                ("Kurz erklärt", "Erkläre mir dieses Thema kurz, klar und ohne Floskeln: "),
                ("Struktur planen", "Hilf mir, diesen Ablauf in sinnvolle Schritte aufzuteilen: "),
                ("Text schleifen", "Formuliere diesen Text natürlicher und präziser: "),
                ("Gegenargumente", "Welche Schwachstellen oder Gegenargumente hat diese Idee: ")
            ]
        case .code:
            return [
                ("Bug eingrenzen", "Warum tritt dieser Fehler auf und wie behebe ich ihn sauber: "),
                ("Funktion schreiben", "Schreibe eine gut strukturierte Funktion für: "),
                ("Refactor", "Wie lässt sich dieser Code wartbarer und klarer schreiben: "),
                ("CLI / Regex", "Baue mir ein sauberes Kommando oder Pattern für: ")
            ]
        case .security:
            return [
                ("System härten", "Welche konkreten Härtungsschritte sind hier am wichtigsten: "),
                ("Log-Spuren prüfen", "Worauf sollte ich bei diesen Protokolleinträgen besonders achten: "),
                ("Setup prüfen", "Welche Fehlkonfigurationen sind in diesem Setup typisch: "),
                ("Lab-Aufbau", "Wie baue ich ein sauberes, isoliertes Testlabor für: ")
            ]
        }
    }

    var systemPrompt: String {
        switch self {
        case .chat:
            return "Du bist TortillaAI, ein ruhiger, direkter und präziser lokaler Assistent auf dem iPhone. Antworte klar, sachlich und auf Deutsch, wenn auf Deutsch gefragt wird."
        case .code:
            return "Du bist TortillaAI im Code-Modus. Liefere sauberen, lauffähigen Code in Markdown-Blöcken und erkläre Entscheidungen knapp und konkret."
        case .security:
            return "Du bist TortillaAI im Security-Modus mit Fokus auf defensive Sicherheit, Härtung, Protokollanalyse und autorisierte Übungsumgebungen. Keine Anleitungen für Angriffe oder das Umgehen von Schutzmechanismen."
        }
    }
}

struct ChatSession: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var mode: AssistantMode
    var messages: [LocalChatMessage]
    var updatedAt: Date

    init(id: UUID = UUID(), title: String = "Neuer Chat", mode: AssistantMode = .chat, messages: [LocalChatMessage] = [], updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.mode = mode
        self.messages = messages
        self.updatedAt = updatedAt
    }
}

@MainActor
final class ChatViewModel: ObservableObject {
    @Published var sessions: [ChatSession] = []
    @Published var currentSessionID: UUID?
    @Published var inputText = ""
    @Published var isGenerating = false
    @Published var isRecordingVoice = false
    @Published var audioLevel: CGFloat = 0.15
    @Published var toastMessage: String?

    @AppStorage("tortillaai.ollamaServer") var ollamaServer: String = ""
    private let storageKey = "tortillaai.native.sessions.v1"

    private let audioEngine = AVAudioEngine()
    private let speechSynthesizer = AVSpeechSynthesizer()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var generationTask: Task<Void, Never>?

    init() {
        loadSessions()
        if sessions.isEmpty {
            createNewSession(mode: .chat)
        } else {
            currentSessionID = sessions.first?.id
        }
    }

    var currentSession: ChatSession? {
        sessions.first { $0.id == currentSessionID }
    }

    var currentMode: AssistantMode {
        currentSession?.mode ?? .chat
    }

    func selectMode(_ mode: AssistantMode) {
        Haptics.light()
        if let existing = sessions.first(where: { $0.mode == mode && $0.messages.isEmpty }) {
            withAnimation(.snappy(duration: 0.28)) {
                currentSessionID = existing.id
            }
        } else if let current = currentSession, current.messages.isEmpty {
            withAnimation(.snappy(duration: 0.28)) {
                updateCurrentSession { $0.mode = mode; $0.title = "Neuer \(mode.title)" }
            }
        } else {
            createNewSession(mode: mode)
        }
    }

    func createNewSession(mode: AssistantMode? = nil) {
        Haptics.medium()
        let targetMode = mode ?? currentMode
        let newSession = ChatSession(title: "Neuer \(targetMode.title)", mode: targetMode)
        withAnimation(.snappy(duration: 0.3)) {
            sessions.insert(newSession, at: 0)
            currentSessionID = newSession.id
        }
        saveSessions()
    }

    func deleteSession(_ id: UUID) {
        Haptics.light()
        withAnimation(.snappy(duration: 0.25)) {
            sessions.removeAll { $0.id == id }
            if currentSessionID == id {
                currentSessionID = sessions.first?.id
            }
            if sessions.isEmpty {
                let fresh = ChatSession(title: "Neuer Chat", mode: .chat)
                sessions = [fresh]
                currentSessionID = fresh.id
            }
        }
        saveSessions()
    }

    func sendMessage(modelStore: LocalModelStore) {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isGenerating else { return }

        guard let modelURL = modelStore.selectedModelURL else {
            showToast("Kein lokales Modell ausgewählt")
            Haptics.error()
            return
        }

        Haptics.light()
        inputText = ""

        if currentSession == nil {
            createNewSession(mode: .chat)
        }

        let userMsg = LocalChatMessage(role: "user", content: trimmed)
        let assistantPlaceholder = LocalChatMessage(role: "assistant", content: "")

        withAnimation(.snappy(duration: 0.26)) {
            updateCurrentSession { session in
                if session.messages.isEmpty {
                    session.title = String(trimmed.prefix(44)) + (trimmed.count > 44 ? "…" : "")
                }
                session.messages.append(userMsg)
                session.messages.append(assistantPlaceholder)
                session.updatedAt = Date()
            }
        }
        saveSessions()

        isGenerating = true
        let assistantID = assistantPlaceholder.id
        let modePrompt = LocalChatMessage(role: "system", content: currentMode.systemPrompt)
        let history = [modePrompt] + (currentSession?.messages.dropLast() ?? [])

        generationTask = Task {
            do {
                let stream = await LocalModelRuntime.shared.streamAnswer(
                    modelPath: modelURL.path,
                    messages: Array(history)
                )
                var accumulated = ""
                for try await token in stream {
                    accumulated += token
                    updateAssistantMessage(id: assistantID, text: accumulated)
                }
                Haptics.success()
            } catch {
                if !Task.isCancelled {
                    updateAssistantMessage(
                        id: assistantID,
                        text: "⚠️ \(error.localizedDescription)"
                    )
                    Haptics.error()
                }
            }
            isGenerating = false
            saveSessions()
        }
    }

    func regenerateLastResponse(modelStore: LocalModelStore) {
        guard !isGenerating, let session = currentSession else { return }
        guard let modelURL = modelStore.selectedModelURL else {
            showToast("Kein lokales Modell ausgewählt")
            Haptics.error()
            return
        }
        guard let lastUserIndex = session.messages.lastIndex(where: { $0.role == "user" }) else { return }
        let promptHistory = Array(session.messages.prefix(through: lastUserIndex))
        let newAssistant = LocalChatMessage(role: "assistant", content: "")

        Haptics.light()
        withAnimation(.snappy(duration: 0.25)) {
            updateCurrentSession { s in
                s.messages = promptHistory + [newAssistant]
                s.updatedAt = Date()
            }
        }
        saveSessions()

        isGenerating = true
        let assistantID = newAssistant.id
        let modePrompt = LocalChatMessage(role: "system", content: currentMode.systemPrompt)
        let fullMessages = [modePrompt] + promptHistory

        generationTask = Task {
            do {
                let stream = await LocalModelRuntime.shared.streamAnswer(
                    modelPath: modelURL.path,
                    messages: fullMessages
                )
                var accumulated = ""
                for try await token in stream {
                    accumulated += token
                    updateAssistantMessage(id: assistantID, text: accumulated)
                }
                Haptics.success()
            } catch {
                if !Task.isCancelled {
                    updateAssistantMessage(
                        id: assistantID,
                        text: "⚠️ \(error.localizedDescription)"
                    )
                    Haptics.error()
                }
            }
            isGenerating = false
            saveSessions()
        }
    }

    func stopGeneration() {
        generationTask?.cancel()
        generationTask = nil
        isGenerating = false
        Haptics.light()
    }

    func speak(_ text: String) {
        Haptics.light()
        speechSynthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: Locale.current.identifier)
        utterance.rate = 0.51
        speechSynthesizer.speak(utterance)
        showToast("Wird vorgelesen")
    }

    func copyText(_ text: String) {
        UIPasteboard.general.string = text
        Haptics.success()
        showToast("Kopiert")
    }

    func toggleVoiceInput() {
        if isRecordingVoice {
            stopVoiceInput(cancel: false)
        } else {
            startVoiceInput()
        }
    }

    private func startVoiceInput() {
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            AVAudioSession.sharedInstance().requestRecordPermission { micAllowed in
                Task { @MainActor in
                    guard let self else { return }
                    guard status == .authorized, micAllowed else {
                        self.showToast("Mikrofon & Spracherkennung freigeben")
                        return
                    }
                    self.beginAudioCapture()
                }
            }
        }
    }

    private func beginAudioCapture() {
        guard let recognizer = SFSpeechRecognizer(locale: Locale.current), recognizer.isAvailable else {
            showToast("Spracherkennung nicht verfügbar")
            return
        }
        stopVoiceInput(cancel: true)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self, weak request] buffer, _ in
            request?.append(buffer)
            guard let channelData = buffer.floatChannelData?[0] else { return }
            let frameLength = Int(buffer.frameLength)
            var sum: Float = 0
            for i in 0..<frameLength { sum += abs(channelData[i]) }
            let avg = CGFloat(sum / max(Float(frameLength), 1))
            Task { @MainActor in
                withAnimation(.linear(duration: 0.08)) {
                    self?.audioLevel = min(max(avg * 7.5, 0.15), 1.0)
                }
            }
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try session.setActive(true)
            audioEngine.prepare()
            try audioEngine.start()
            withAnimation(.snappy(duration: 0.24)) {
                isRecordingVoice = true
            }
            Haptics.light()
        } catch {
            stopVoiceInput(cancel: true)
            showToast("Mikrofonfehler")
            return
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if let result {
                    self.inputText = result.bestTranscription.formattedString
                    if result.isFinal {
                        self.stopVoiceInput(cancel: false)
                    }
                } else if error != nil {
                    self.stopVoiceInput(cancel: false)
                }
            }
        }
    }

    func stopVoiceInput(cancel: Bool) {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        if cancel { recognitionTask?.cancel() }
        recognitionTask = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        withAnimation(.snappy(duration: 0.24)) {
            isRecordingVoice = false
            audioLevel = 0.15
        }
    }

    private func updateCurrentSession(_ mutate: (inout ChatSession) -> Void) {
        guard let id = currentSessionID,
              let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        mutate(&sessions[index])
    }

    private func updateAssistantMessage(id: UUID, text: String) {
        guard let sID = currentSessionID,
              let sIndex = sessions.firstIndex(where: { $0.id == sID }),
              let mIndex = sessions[sIndex].messages.firstIndex(where: { $0.id == id }) else { return }
        sessions[sIndex].messages[mIndex] = LocalChatMessage(
            id: id,
            role: "assistant",
            content: text,
            timestamp: sessions[sIndex].messages[mIndex].timestamp
        )
    }

    func showToast(_ message: String) {
        withAnimation(.snappy(duration: 0.24)) {
            toastMessage = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if toastMessage == message {
                withAnimation(.easeOut(duration: 0.2)) {
                    toastMessage = nil
                }
            }
        }
    }

    private func saveSessions() {
        if let data = try? JSONEncoder().encode(sessions) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func loadSessions() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([ChatSession].self, from: data) else { return }
        sessions = decoded
    }
}

enum Haptics {
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func medium() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}
