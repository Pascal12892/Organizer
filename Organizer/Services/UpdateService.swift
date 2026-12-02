import Combine
import Foundation
import Observation
import Sparkle

/// Automatische Updates über Sparkle. Organizer selbst hat keinen Internetzugang:
/// Prüfen und Herunterladen übernimmt Sparkles eigener Download-Dienst (XPC), Installieren der Installer-Dienst.
/// Die Update-Liste (`appcast.xml`) liegt im Repository; jedes Update ist mit einem EdDSA-Schlüssel signiert.
@Observable
final class UpdateService {
    @ObservationIgnored private let controller: SPUStandardUpdaterController?
    @ObservationIgnored private var cancellable: AnyCancellable?
    /// Ob „Nach Updates suchen …“ gerade möglich ist (nicht während einer laufenden Prüfung).
    private(set) var canCheckForUpdates = false

    /// - Parameter enabled: `false` in Previews und Tests – dann startet kein Updater.
    init(enabled: Bool) {
        guard enabled else {
            controller = nil
            return
        }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        self.controller = controller
        cancellable = controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in self?.canCheckForUpdates = value }
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    /// Täglich automatisch prüfen (Einstellung von Sparkle, in den Benutzereinstellungen gespeichert).
    var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    var lastCheck: Date? { controller?.updater.lastUpdateCheckDate }

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }
}
