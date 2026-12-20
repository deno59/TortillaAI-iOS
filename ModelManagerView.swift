import SwiftUI

struct ModelManagerView: View {
    @ObservedObject var store: LocalModelStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [Color(red: 0.12, green: 0.13, blue: 0.11),
                                        Color(red: 0.045, green: 0.055, blue: 0.05)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        introCard
                        ForEach(LocalModelDescriptor.catalog) { descriptor in
                            modelCard(descriptor)
                        }
                        privacyCard
                        if !store.statusMessage.isEmpty {
                            Label(store.statusMessage, systemImage: store.isDownloading ? "arrow.down.circle" : "checkmark.circle.fill")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(store.isDownloading ? Color.yellow : Color.green)
                                .padding(.horizontal, 4)
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Modelle auf dem iPhone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fertig") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .alert("Download fehlgeschlagen", isPresented: Binding(
                get: { !store.errorMessage.isEmpty },
                set: { if !$0 { store.clearError() } }
            )) {
                Button("OK", role: .cancel) { store.clearError() }
            } message: {
                Text(store.errorMessage)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(Color(red: 0.98, green: 0.82, blue: 0.47))
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 3) {
                    Text("TortillaAI · Lokal")
                        .font(.headline)
                    Text("Lade ein Modell einmal runter von qwen")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Text("Danach antwortet die KI direkt auf diesem iPhone. Ein PC oder eine Ollama-Verbindung ist dafür nicht nötig.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .modifier(LiquidGlassCard())
    }

    private func modelCard(_ descriptor: LocalModelDescriptor) -> some View {
        let installed = store.installedModelIDs.contains(descriptor.id)
        let selected = store.selectedModelID == descriptor.id
        let isThisDownloading = store.isDownloading && store.downloadingModelID == descriptor.id

        return VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: selected ? "checkmark.seal.fill" : "cpu")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(selected ? Color.green : Color(red: 0.96, green: 0.8, blue: 0.46))
                    .frame(width: 42, height: 42)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text(descriptor.title).font(.headline)
                    Text(descriptor.detail).font(.subheadline).foregroundStyle(.secondary)
                    Text("GGUF · 4-bit · \(descriptor.size)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
                if installed {
                    Button(role: .destructive) { store.delete(descriptor) } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("\(descriptor.title) löschen")
                }
            }

            if isThisDownloading {
                ProgressView(value: store.progress)
                    .tint(Color(red: 0.97, green: 0.79, blue: 0.43))
                HStack {
                    Text("Download läuft")
                    Spacer()
                    Text("\(Int(store.progress * 100)) %")
                        .monospacedDigit()
                    Button("Abbrechen") { store.cancelDownload() }
                        .padding(.leading, 7)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            } else if installed {
                Button {
                    store.select(descriptor.id)
                } label: {
                    Label(selected ? "Aktives Modell" : "Dieses Modell nutzen",
                          systemImage: selected ? "checkmark.circle.fill" : "arrow.uturn.forward.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(selected ? Color.green.opacity(0.8) : Color(red: 0.79, green: 0.61, blue: 0.27))
                .disabled(selected)
            } else {
                Button {
                    store.startDownload(descriptor)
                } label: {
                    Label("Aufs iPhone laden · \(descriptor.size)", systemImage: "arrow.down.to.line")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.79, green: 0.61, blue: 0.27))
                .disabled(store.isDownloading)
            }
        }
        .padding(18)
        .modifier(LiquidGlassCard())
    }

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Modell und Chats bleiben auf deinem Gerät", systemImage: "iphone.gen3.radiowaves.left.and.right")
                .font(.subheadline.weight(.semibold))
            Text("Die Modelldatei kommt von Hugging Face. TortillaAI führt sie anschließend mit llama.cpp lokal aus. Die Anfrage wird nicht an Ollama, einen Cloud-Dienst oder deinen PC gesendet.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Link("Modelle und Lizenz ansehen", destination: URL(string: "https://huggingface.co/bartowski/Qwen_Qwen3-0.6B-GGUF")!)
                .font(.caption.weight(.medium))
                .tint(Color(red: 0.98, green: 0.82, blue: 0.47))
        }
        .padding(18)
        .modifier(LiquidGlassCard())
    }
}

private struct LiquidGlassCard: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(.white.opacity(0.08), lineWidth: 1))
        }
#else
        content.background(.ultraThinMaterial, in: shape)
            .overlay(shape.stroke(.white.opacity(0.08), lineWidth: 1))
#endif
    }
}
