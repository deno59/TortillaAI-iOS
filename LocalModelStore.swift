import Combine
import Foundation

struct LocalModelDescriptor: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let fileName: String
    let size: String
    let expectedBytes: Int64
    let downloadURL: URL

    static let catalog: [LocalModelDescriptor] = [
        LocalModelDescriptor(
            id: "qwen3:0.6b-q4",
            title: "Qwen3 · 0,6B",
            detail: "Klein und für den Einstieg geeignet",
            fileName: "Qwen_Qwen3-0.6B-Q4_K_M.gguf",
            size: "ca. 484 MB",
            expectedBytes: 484_000_000,
            downloadURL: URL(string: "https://huggingface.co/bartowski/Qwen_Qwen3-0.6B-GGUF/resolve/main/Qwen_Qwen3-0.6B-Q4_K_M.gguf")!
        ),
        LocalModelDescriptor(
            id: "qwen3:1.7b-q4",
            title: "Qwen3 · 1,7B",
            detail: "Stärker, braucht mehr Speicher",
            fileName: "Qwen_Qwen3-1.7B-Q4_K_M.gguf",
            size: "ca. 1,28 GB",
            expectedBytes: 1_280_000_000,
            downloadURL: URL(string: "https://huggingface.co/bartowski/Qwen_Qwen3-1.7B-GGUF/resolve/main/Qwen_Qwen3-1.7B-Q4_K_M.gguf")!
        )
    ]
}

extension Notification.Name {
    static let tortillaLocalModelsChanged = Notification.Name("TortillaLocalModelsChanged")
}

private final class ModelDownloadDelegate: NSObject, URLSessionDownloadDelegate {
    var progress: ((Double) -> Void)?
    var downloaded: ((URL, URLResponse?) -> Void)?
    var completed: ((Error?) -> Void)?

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        progress?(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        downloaded?(location, downloadTask.response)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { completed?(error) }
    }
}

@MainActor
final class LocalModelStore: ObservableObject {
    static let selectedModelKey = "tortillaai.localModelID"

    @Published private(set) var installedModelIDs: Set<String> = []
    @Published private(set) var isDownloading = false
    @Published private(set) var progress = 0.0
    @Published private(set) var downloadingModelID: String?
    @Published private(set) var statusMessage = ""
    @Published private(set) var errorMessage = ""
    @Published private(set) var selectedModelID: String

    private let fileManager = FileManager.default
    private var downloadSession: URLSession?
    private var downloadTask: URLSessionDownloadTask?
    private var downloadDelegate: ModelDownloadDelegate?

    init() {
        selectedModelID = UserDefaults.standard.string(forKey: Self.selectedModelKey) ?? "qwen3:0.6b-q4"
        refreshInstalledModels()
    }

    var installedModels: [LocalModelDescriptor] {
        LocalModelDescriptor.catalog.filter { installedModelIDs.contains($0.id) }
    }

    var selectedModelURL: URL? { modelURL(for: selectedModelID) }

    func modelURL(for id: String) -> URL? {
        guard let descriptor = LocalModelDescriptor.catalog.first(where: { $0.id == id }) else { return nil }
        let url = modelsDirectory.appendingPathComponent(descriptor.fileName)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    func select(_ id: String) {
        guard installedModelIDs.contains(id) else { return }
        selectedModelID = id
        UserDefaults.standard.set(id, forKey: Self.selectedModelKey)
        NotificationCenter.default.post(name: .tortillaLocalModelsChanged, object: nil)
    }

    func refreshInstalledModels() {
        installedModelIDs = Set(LocalModelDescriptor.catalog.compactMap { descriptor in
            fileManager.fileExists(atPath: modelsDirectory.appendingPathComponent(descriptor.fileName).path) ? descriptor.id : nil
        })
        if !installedModelIDs.contains(selectedModelID), let first = installedModels.first {
            selectedModelID = first.id
            UserDefaults.standard.set(first.id, forKey: Self.selectedModelKey)
        }
    }

    func startDownload(_ descriptor: LocalModelDescriptor) {
        guard !isDownloading, !installedModelIDs.contains(descriptor.id) else { return }
        do {
            try fileManager.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
            let values = try modelsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            if let available = values.volumeAvailableCapacityForImportantUsage,
               available < descriptor.expectedBytes + 300_000_000 {
                errorMessage = "Auf dem iPhone ist nicht genug freier Speicher für dieses Modell."
                return
            }
        } catch {
            errorMessage = "Der Modellordner konnte nicht vorbereitet werden: \(error.localizedDescription)"
            return
        }

        errorMessage = ""
        statusMessage = "Modell wird heruntergeladen …"
        progress = 0
        isDownloading = true
        downloadingModelID = descriptor.id
        let destination = modelsDirectory.appendingPathComponent(descriptor.fileName)
        let fileManager = self.fileManager

        let delegate = ModelDownloadDelegate()
        delegate.progress = { [weak self] value in
            DispatchQueue.main.async { self?.progress = min(max(value, 0), 1) }
        }
        delegate.downloaded = { [weak self] temporaryURL, response in
            guard let self else { return }
            do {
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    throw NSError(domain: "TortillaAI.ModelDownload", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: "Hugging Face hat den Modelldownload abgelehnt."])
                }
                let attributes = try fileManager.attributesOfItem(atPath: temporaryURL.path)
                let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
                guard size >= descriptor.expectedBytes * 9 / 10,
                      size <= descriptor.expectedBytes + 150_000_000 else {
                    throw NSError(domain: "TortillaAI.ModelDownload", code: 2,
                                  userInfo: [NSLocalizedDescriptionKey: "Die heruntergeladene Modelldatei ist unvollständig."])
                }
                if fileManager.fileExists(atPath: destination.path) { try fileManager.removeItem(at: destination) }
                try fileManager.moveItem(at: temporaryURL, to: destination)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                var protectedURL = destination
                try? protectedURL.setResourceValues(values)
                DispatchQueue.main.async {
                    self.installedModelIDs.insert(descriptor.id)
                    self.selectedModelID = descriptor.id
                    UserDefaults.standard.set(descriptor.id, forKey: Self.selectedModelKey)
                    self.isDownloading = false
                    self.downloadingModelID = nil
                    self.progress = 1
                    self.statusMessage = "Modell ist installiert und bereit."
                    self.downloadTask = nil
                    self.downloadSession?.finishTasksAndInvalidate()
                    self.downloadSession = nil
                    self.downloadDelegate = nil
                    NotificationCenter.default.post(name: .tortillaLocalModelsChanged, object: nil)
                }
            } catch {
                DispatchQueue.main.async { self.failDownload(error.localizedDescription) }
            }
        }
        delegate.completed = { [weak self] error in
            guard let error else { return }
            DispatchQueue.main.async {
                let nsError = error as NSError
                self?.failDownload(nsError.code == NSURLErrorCancelled ? "Download abgebrochen." : error.localizedDescription)
            }
        }
        downloadDelegate = delegate
        let configuration = URLSessionConfiguration.default
        configuration.waitsForConnectivity = true
        downloadSession = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        downloadTask = downloadSession?.downloadTask(with: descriptor.downloadURL)
        downloadTask?.resume()
    }

    func cancelDownload() {
        downloadTask?.cancel()
        downloadSession?.invalidateAndCancel()
        downloadTask = nil
        downloadSession = nil
        downloadDelegate = nil
        isDownloading = false
        downloadingModelID = nil
        statusMessage = "Download abgebrochen."
        progress = 0
    }

    func delete(_ descriptor: LocalModelDescriptor) {
        guard let url = modelURL(for: descriptor.id) else { return }
        Task {
            await LocalModelRuntime.shared.unload(path: url.path)
            try? fileManager.removeItem(at: url)
            installedModelIDs.remove(descriptor.id)
            if selectedModelID == descriptor.id {
                selectedModelID = installedModels.first?.id ?? "qwen3:0.6b-q4"
                UserDefaults.standard.set(selectedModelID, forKey: Self.selectedModelKey)
            }
            statusMessage = "Modell vom iPhone entfernt."
            NotificationCenter.default.post(name: .tortillaLocalModelsChanged, object: nil)
        }
    }

    private var modelsDirectory: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("TortillaAI/Models", isDirectory: true)
    }

    private func failDownload(_ message: String) {
        isDownloading = false
        downloadingModelID = nil
        downloadTask = nil
        downloadSession?.invalidateAndCancel()
        downloadSession = nil
        downloadDelegate = nil
        statusMessage = ""
        errorMessage = message
    }

    func clearError() { errorMessage = "" }
}
