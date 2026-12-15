import SwiftUI

@main
struct TortillaAIApp: App {
    var body: some Scene {
        WindowGroup {
            TortillaRootView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private enum StudioPalette {
    static let canvas = Color(red: 0.035, green: 0.038, blue: 0.043)
    static let surface = Color(red: 0.075, green: 0.080, blue: 0.088)
    static let elevated = Color(red: 0.112, green: 0.119, blue: 0.132)
    static let userBubble = Color(red: 0.155, green: 0.165, blue: 0.185)
    static let hairline = Color.white.opacity(0.08)
    static let textPrimary = Color(red: 0.95, green: 0.955, blue: 0.965)
    static let textSecondary = Color.white.opacity(0.56)
    static let textMuted = Color.white.opacity(0.38)
}

struct TortillaRootView: View {
    @StateObject private var modelStore = LocalModelStore()
    @StateObject private var chatVM = ChatViewModel()
    @State private var showModelManager = false
    @State private var showSidebar = false
    private let historyDrawerWidth: CGFloat = 320
    @AppStorage("tortillaai.modelManagerSeen") private var modelManagerSeen = false
    @FocusState private var isInputFocused: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            StudioPalette.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                modeTabs
                Rectangle()
                    .fill(StudioPalette.hairline)
                    .frame(height: 1)
                conversationFeed
                composerDock
            }
            .offset(x: showSidebar ? historyDrawerWidth : 0)
            .scaleEffect(showSidebar ? 0.97 : 1.0)
            .disabled(showSidebar)
            .animation(.snappy(duration: 0.3), value: showSidebar)

            if showSidebar {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture {
                        withAnimation(.snappy(duration: 0.28)) {
                            showSidebar = false
                        }
                    }

                historyDrawer
                    .transition(.move(edge: .leading))
                    .zIndex(2)
            }

            if let toast = chatVM.toastMessage {
                VStack {
                    Text(toast)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(StudioPalette.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(StudioPalette.elevated, in: Capsule())
                        .overlay(Capsule().stroke(StudioPalette.hairline, lineWidth: 1))
                        .padding(.top, 56)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showModelManager) {
            ModelManagerView(store: modelStore)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .task {
            guard !modelManagerSeen, modelStore.installedModels.isEmpty else { return }
            modelManagerSeen = true
            try? await Task.sleep(nanoseconds: 500_000_000)
            showModelManager = true
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                Haptics.light()
                isInputFocused = false
                withAnimation(.snappy(duration: 0.3)) {
                    showSidebar.toggle()
                }
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(StudioPalette.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(StudioPalette.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(StudioPalette.hairline, lineWidth: 1))
            }
            .buttonStyle(TactileButtonStyle())

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("TortillaAI")
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(StudioPalette.textPrimary)
                    Circle()
                        .fill(modelStore.selectedModelURL != nil ? Color(red: 0.32, green: 0.82, blue: 0.52) : Color(red: 0.92, green: 0.62, blue: 0.24))
                        .frame(width: 6, height: 6)
                }
                Text(activeModelLabel)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(StudioPalette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            Button {
                chatVM.createNewSession()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(StudioPalette.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(StudioPalette.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(StudioPalette.hairline, lineWidth: 1))
            }
            .buttonStyle(TactileButtonStyle())

            Button {
                Haptics.light()
                showModelManager = true
            } label: {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        Image(systemName: "cpu")
                            .font(.system(size: 12, weight: .medium))
                        Text("Modelle")
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 8)

                    Image(systemName: "cpu")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 36, height: 36)
                }
                .foregroundStyle(StudioPalette.textPrimary)
                .padding(.vertical, 4)
                .background(StudioPalette.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(StudioPalette.hairline, lineWidth: 1))
            }
            .buttonStyle(TactileButtonStyle())
            .accessibilityLabel("Modelle")
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var modeTabs: some View {
        HStack(spacing: 20) {
            ForEach(AssistantMode.allCases) { mode in
                let selected = chatVM.currentMode == mode
                Button {
                    chatVM.selectMode(mode)
                } label: {
                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: mode.icon)
                                .font(.system(size: 12, weight: .medium))
                            Text(mode.title)
                                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                        }
                        .foregroundStyle(selected ? StudioPalette.textPrimary : StudioPalette.textSecondary)

                        ZStack {
                            Capsule()
                                .fill(Color.clear)
                                .frame(height: 2)
                            if selected {
                                Capsule()
                                    .fill(mode.accentColor)
                                    .frame(height: 2)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.top, 4)
    }

    private var activeModelLabel: String {
        if let active = modelStore.installedModels.first(where: { $0.id == modelStore.selectedModelID }) {
            return "\(active.title) · Lokal"
        }
        return "Kein Modell aktiv"
    }

    private var conversationFeed: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 16) {
                    if let session = chatVM.currentSession, !session.messages.isEmpty {
                        ForEach(Array(session.messages.enumerated()), id: \.element.id) { index, message in
                            let isLastAssistant = message.role == "assistant" && index == session.messages.count - 1
                            MessageRowView(
                                message: message,
                                modeAccent: chatVM.currentMode.accentColor,
                                isStreaming: chatVM.isGenerating && message.id == session.messages.last?.id,
                                showRegenerate: isLastAssistant && !chatVM.isGenerating && !message.content.isEmpty,
                                onCopy: { chatVM.copyText(message.content) },
                                onSpeak: { chatVM.speak(message.content) },
                                onRegenerate: { chatVM.regenerateLastResponse(modelStore: modelStore) }
                            )
                            .id(message.id)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }
                    } else {
                        EditorialStartView(
                            mode: chatVM.currentMode,
                            onSelectPrompt: { prompt in
                                Haptics.light()
                                chatVM.inputText = prompt
                                isInputFocused = true
                            }
                        )
                        .id("start-view")
                        .padding(.top, 24)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: chatVM.currentSession?.messages.last?.content) { _ in
                if let lastID = chatVM.currentSession?.messages.last?.id {
                    withAnimation(.easeOut(duration: 0.14)) {
                        proxy.scrollTo(lastID, anchor: .bottom)
                    }
                }
            }
            .onChange(of: chatVM.currentSessionID) { _ in
                if let lastID = chatVM.currentSession?.messages.last?.id {
                    proxy.scrollTo(lastID, anchor: .bottom)
                } else {
                    proxy.scrollTo("start-view", anchor: .top)
                }
            }
        }
    }

    private var composerDock: some View {
        VStack(spacing: 8) {
            if chatVM.isRecordingVoice {
                HStack(spacing: 10) {
                    LevelMeterStrip(level: chatVM.audioLevel, tint: chatVM.currentMode.accentColor)
                    Text("Diktat aktiv")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(StudioPalette.textSecondary)
                    Spacer()
                    Button("Übernehmen") {
                        chatVM.stopVoiceInput(cancel: false)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(StudioPalette.textPrimary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(StudioPalette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(StudioPalette.hairline, lineWidth: 1))
                .padding(.horizontal, 16)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    chatVM.toggleVoiceInput()
                } label: {
                    Image(systemName: chatVM.isRecordingVoice ? "mic.slash.fill" : "mic")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(chatVM.isRecordingVoice ? Color(red: 0.95, green: 0.36, blue: 0.36) : StudioPalette.textSecondary)
                        .frame(width: 36, height: 36)
                        .background(StudioPalette.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(TactileButtonStyle())

                TextField("Nachricht schreiben…", text: $chatVM.inputText, axis: .vertical)
                    .lineLimit(1...6)
                    .font(.system(size: 15))
                    .foregroundStyle(StudioPalette.textPrimary)
                    .focused($isInputFocused)
                    .padding(.vertical, 8)
                    .submitLabel(.send)
                    .onSubmit {
                        chatVM.sendMessage(modelStore: modelStore)
                    }

                if chatVM.isGenerating {
                    Button {
                        chatVM.stopGeneration()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.black)
                            .frame(width: 36, height: 36)
                            .background(StudioPalette.textPrimary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(TactileButtonStyle())
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                } else {
                    let canSend = !chatVM.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    Button {
                        chatVM.sendMessage(modelStore: modelStore)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(canSend ? Color.black : StudioPalette.textMuted)
                            .frame(width: 36, height: 36)
                            .background(
                                canSend ? chatVM.currentMode.accentColor : StudioPalette.elevated,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }
                    .buttonStyle(TactileButtonStyle())
                    .disabled(!canSend)
                    .animation(.easeOut(duration: 0.16), value: canSend)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(StudioPalette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(StudioPalette.hairline, lineWidth: 1)
            )
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
    }

    private var historyDrawer: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Verlauf")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(StudioPalette.textPrimary)
                Spacer()
                Button {
                    chatVM.createNewSession()
                    withAnimation(.snappy(duration: 0.28)) {
                        showSidebar = false
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(StudioPalette.textPrimary)
                        .frame(width: 30, height: 30)
                        .background(StudioPalette.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(TactileButtonStyle())
            }
            .padding(.top, 10)

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(chatVM.sessions) { session in
                        let isCurrent = chatVM.currentSessionID == session.id
                        HStack(spacing: 8) {
                            Button {
                                Haptics.light()
                                chatVM.currentSessionID = session.id
                                withAnimation(.snappy(duration: 0.28)) {
                                    showSidebar = false
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: session.mode.icon)
                                        .font(.system(size: 11))
                                        .foregroundStyle(session.mode.accentColor)
                                        .frame(width: 14)
                                    Text(session.title)
                                        .font(.system(size: 13, weight: isCurrent ? .medium : .regular))
                                        .foregroundStyle(isCurrent ? StudioPalette.textPrimary : StudioPalette.textSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)

                            Button(role: .destructive) {
                                chatVM.deleteSession(session.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(StudioPalette.textMuted)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            isCurrent ? StudioPalette.elevated : Color.clear,
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                    }
                }
            }

            Spacer()

            Rectangle()
                .fill(StudioPalette.hairline)
                .frame(height: 1)

            HStack(spacing: 8) {
                Image(systemName: "internaldrive")
                    .font(.system(size: 12))
                    .foregroundStyle(StudioPalette.textSecondary)
                Text("On-Device · Keine Cloud")
                    .font(.system(size: 11))
                    .foregroundStyle(StudioPalette.textSecondary)
            }
        }
        .padding(16)
        .frame(width: historyDrawerWidth)
        .frame(maxHeight: .infinity)
        .background(StudioPalette.surface)
        .overlay(alignment: .trailing) {
            Rectangle().fill(StudioPalette.hairline).frame(width: 1)
        }
    }
}

private struct EditorialStartView: View {
    let mode: AssistantMode
    let onSelectPrompt: (String) -> Void
    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(mode.heading)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(StudioPalette.textPrimary)
                Text(mode.subtitle)
                    .font(.system(size: 14))
                    .foregroundStyle(StudioPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 8) {
                ForEach(Array(mode.suggestions.enumerated()), id: \.offset) { idx, item in
                    Button {
                        onSelectPrompt(item.prompt)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(StudioPalette.textPrimary)
                                Text(item.prompt)
                                    .font(.system(size: 12))
                                    .foregroundStyle(StudioPalette.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.left")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(StudioPalette.textMuted)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(StudioPalette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(StudioPalette.hairline, lineWidth: 1))
                    }
                    .buttonStyle(TactileButtonStyle())
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 8)
                    .animation(.easeOut(duration: 0.24).delay(Double(idx) * 0.045), value: appeared)
                }
            }
        }
        .onAppear { appeared = true }
        .onChange(of: mode) { _ in
            appeared = false
            withAnimation(.easeOut(duration: 0.2)) {
                appeared = true
            }
        }
    }
}

private struct MessageRowView: View {
    let message: LocalChatMessage
    let modeAccent: Color
    let isStreaming: Bool
    let showRegenerate: Bool
    let onCopy: () -> Void
    let onSpeak: () -> Void
    let onRegenerate: () -> Void

    private var isUser: Bool { message.role == "user" }

    var body: some View {
        if isUser {
            HStack {
                Spacer(minLength: 48)
                Text(message.content)
                    .font(.system(size: 15))
                    .foregroundStyle(StudioPalette.textPrimary)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(StudioPalette.userBubble, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(StudioPalette.hairline, lineWidth: 1))
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Rectangle()
                        .fill(modeAccent)
                        .frame(width: 2, height: 12)
                    Text("TortillaAI")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(StudioPalette.textSecondary)
                }

                if message.content.isEmpty && isStreaming {
                    StreamDots()
                        .padding(.vertical, 4)
                } else {
                    HStack(alignment: .lastTextBaseline, spacing: 3) {
                        Text(LocalizedStringKey(message.content))
                            .font(.system(size: 15))
                            .foregroundStyle(StudioPalette.textPrimary)
                            .textSelection(.enabled)
                        if isStreaming {
                            CaretBar(color: modeAccent)
                        }
                    }
                }

                if !message.content.isEmpty && !isStreaming {
                    HStack(spacing: 14) {
                        Button(action: onCopy) {
                            Label("Kopieren", systemImage: "doc.on.doc")
                        }
                        Button(action: onSpeak) {
                            Label("Vorlesen", systemImage: "speaker.wave.2")
                        }
                        if showRegenerate {
                            Button(action: onRegenerate) {
                                Label("Neu", systemImage: "arrow.clockwise")
                            }
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(StudioPalette.textMuted)
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(StudioPalette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(StudioPalette.hairline, lineWidth: 1))
        }
    }
}

private struct TactileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct CaretBar: View {
    let color: Color
    @State private var on = true

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(width: 2, height: 14)
            .opacity(on ? 0.9 : 0.15)
            .animation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true), value: on)
            .onAppear { on = false }
    }
}

private struct LevelMeterStrip: View {
    let level: CGFloat
    let tint: Color
    private let weights: [CGFloat] = [0.4, 0.75, 1.0, 0.65, 0.45]

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<weights.count, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(tint)
                    .frame(width: 2.5, height: max(5, 16 * level * weights[i]))
            }
        }
        .frame(height: 18)
    }
}

private struct StreamDots: View {
    @State private var active = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(StudioPalette.textSecondary)
                    .frame(width: 5, height: 5)
                    .opacity(active ? 1.0 : 0.28)
                    .animation(
                        .easeInOut(duration: 0.5)
                            .repeatForever(autoreverses: true)
                            .delay(Double(i) * 0.14),
                        value: active
                    )
            }
        }
        .onAppear { active = true }
    }
}
