// AirDrop in the island. macOS tells any app that asks how a file arriving in a folder is getting on (it's how
// Finder draws the bar under the icon), so nothing in the folder is read. Accepting stays with macOS.

import AppKit

@MainActor
final class AirDrop: NSObject, NSSharingServiceDelegate {
    static let shared = AirDrop()
    private static let symbol = "airplayaudio"
    private var subscriber: Any?
    private var watching: [String: NSKeyValueObservation] = [:]
    private var arriving: [String: (name: String, fraction: Double)] = [:]
    private var arrived: [String] = []
    private var sending: NSSharingService?

    func start(in folder: URL? = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first) {
        guard subscriber == nil, let folder else { return }
        subscriber = Progress.addSubscriber(forFileURL: folder) { progress in
            // Browsers use the same channel for downloads. Only AirDrop says "receiving".
            guard progress.userInfo[.fileOperationKindKey] as? Progress.FileOperationKind == .receiving
                    || progress.userInfo[.fileOperationKindKey] as? String == Progress.FileOperationKind.receiving.rawValue else { return nil }
            let id = UUID().uuidString
            let name = (progress.userInfo[.fileURLKey] as? URL)?.lastPathComponent ?? "File"
            let report: @Sendable (Double) -> Void = { fraction in Task { @MainActor in AirDrop.shared.receiving(id, name: name, fraction: fraction) } }
            let observation = progress.observe(\.fractionCompleted) { p, _ in report(p.fractionCompleted) }
            Task { @MainActor in AirDrop.shared.watching[id] = observation }
            report(progress.fractionCompleted)
            return { Task { @MainActor in AirDrop.shared.ended(id) } }
        }
    }

    func stop() {
        if let subscriber { Progress.removeSubscriber(subscriber) }
        subscriber = nil
        Array(arriving.keys).forEach { LiveCenter.shared.endActivity(Self.activity($0)) }
        watching = [:]; arriving = [:]; arrived = []
    }

    private static func activity(_ id: String) -> String { "airdrop-" + id }

    func receiving(_ id: String, name: String, fraction: Double) {
        guard P.airDrop else { return }
        let fraction = max(0, min(1, fraction))
        arriving[id] = (name, fraction)
        LiveCenter.shared.upsertActivity(LiveActivity(id: Self.activity(id), app: "AirDrop", symbol: Self.symbol, title: name, detail: "",
                                                      progress: (fraction * 100).rounded() / 100, source: .airDrop))
    }

    func ended(_ id: String) {
        watching[id] = nil
        guard let file = arriving.removeValue(forKey: id) else { return }
        LiveCenter.shared.endActivity(Self.activity(id))
        if file.fraction >= 1 { arrived.append(file.name) }
        guard arriving.isEmpty, let first = arrived.first else { return }
        say("AirDrop received", arrived.count == 1 ? first : "\(arrived.count) files")
        arrived = []
    }

    private func say(_ title: String, _ detail: String) {
        guard P.airDrop else { return }
        LiveCenter.shared.post(title: title, detail: detail, kind: "airdrop", notify: false)
    }

    // MARK: sending from the Shelf

    /// False when AirDrop can't take these files right now.
    func send(_ urls: [URL]) -> Bool {
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else { return false }
        service.delegate = self
        sending = service
        service.perform(withItems: urls)
        return true
    }

    func sharingService(_ service: NSSharingService, didShareItems items: [Any]) {
        sending = nil
        say("AirDrop sent", items.count == 1 ? (items.first as? URL)?.lastPathComponent ?? "1 file" : "\(items.count) files")
    }

    func sharingService(_ service: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        sending = nil
        guard (error as? CocoaError)?.code != .userCancelled else { return }
        say("AirDrop didn't send", error.localizedDescription)
    }
}
