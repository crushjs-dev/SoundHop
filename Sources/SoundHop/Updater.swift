import AppKit

/// Looks for a newer GitHub release. The repository comes from Info.plist, set by `UPDATE_REPO` in build.sh.
@MainActor
final class Updater: ObservableObject {
    enum State: Equatable {
        case idle, checking, upToDate
        case available(version: String, page: URL)
        case failed(String)
    }

    private struct Release: Decodable {
        let tag_name: String
        let html_url: URL
    }

    @Published private(set) var state = State.idle
    @Published var automatic = UserDefaults.standard.object(forKey: "autoCheckUpdates") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(automatic, forKey: "autoCheckUpdates")
            if automatic { checkIfDue() }
        }
    }

    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    let repository: String?
    private var timer: Timer?

    init() {
        let value = Bundle.main.object(forInfoDictionaryKey: "SHUpdateRepository") as? String ?? ""
        repository = value.isEmpty ? nil : value
    }

    func start() {
        guard repository != nil else { return }
        checkIfDue()
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
    }

    /// At most one automatic check a day.
    private func checkIfDue() {
        let last = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
        guard automatic, abs(last.timeIntervalSinceNow) > 86_400 else { return }
        Task { await check() }
    }

    func check() async {
        guard let repository, state != .checking,
              let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else { return }
        state = .checking
        UserDefaults.standard.set(Date(), forKey: "lastUpdateCheck")
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("SoundHop", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                state = .failed(status == 404 ? "No published releases found." : "GitHub returned an error (\(status)).")
                return
            }
            let release = try JSONDecoder().decode(Release.self, from: data)
            let latest = release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name
            let isNewer = latest.compare(version, options: .numeric) == .orderedDescending
            state = isNewer ? .available(version: latest, page: release.html_url) : .upToDate
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func openDownloadPage() {
        if case .available(_, let page) = state, page.scheme == "https" { NSWorkspace.shared.open(page) }
    }
}
