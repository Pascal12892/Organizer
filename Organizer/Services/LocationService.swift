import CoreLocation
import Observation
import OrganizerCore

/// Bestimmt den Standort für die Gebetszeiten über den Ortungsdienst des Mac.
/// Klappt das nicht (aus, abgelehnt, kein WLAN), bleibt der zuletzt gespeicherte Ort gültig.
/// Der Standort wird nur in den Einstellungen auf diesem Mac gespeichert.
@Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    enum State: Equatable {
        case idle
        case locating
        case failed(String)
    }

    private let settings: SettingsStore
    @ObservationIgnored private let manager = CLLocationManager()
    private(set) var state: State = .idle
    private(set) var authorization: CLAuthorizationStatus
    @ObservationIgnored private var lastRequest: Date?

    /// So oft wird höchstens nachgefragt (z. B. beim Aktivieren der App).
    static let refreshInterval: TimeInterval = 30 * 60
    /// Ein bekannter Ort in dieser Nähe gibt dem Standort seinen Namen.
    static let cityRadius: Double = 25

    init(settings: SettingsStore) {
        self.settings = settings
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    var isDenied: Bool { authorization == .denied || authorization == .restricted }

    /// Fragt den Standort ab, wenn der automatische Ort eingeschaltet ist.
    /// - Parameter force: auch dann, wenn die letzte Abfrage noch nicht lange her ist.
    func refreshIfNeeded(force: Bool = false) {
        let prayer = settings.settings.prayer
        guard prayer.isEnabled, prayer.usesCurrentLocation else { return }
        if !force, let lastRequest, Date.now.timeIntervalSince(lastRequest) < Self.refreshInterval { return }
        lastRequest = .now
        guard CLLocationManager.locationServicesEnabled() else {
            state = .failed(L("Die Ortungsdienste des Mac sind ausgeschaltet. Es gilt der zuletzt bekannte Ort."))
            return
        }
        switch manager.authorizationStatus {
        case .notDetermined:
            state = .locating
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            state = .failed(L("Organizer darf den Standort nicht verwenden. Es gilt der zuletzt bekannte Ort."))
        default:
            state = .locating
            manager.requestLocation()
        }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            switch status {
            case .authorized, .authorizedAlways:
                if self.state == .locating { self.manager.requestLocation() }
            case .denied, .restricted:
                if self.state == .locating {
                    self.state = .failed(L("Organizer darf den Standort nicht verwenden. Es gilt der zuletzt bekannte Ort."))
                }
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let latitude = location.coordinate.latitude, longitude = location.coordinate.longitude
        Task { @MainActor in self.apply(latitude: latitude, longitude: longitude) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let message = localizedMessage(error)
        Task { @MainActor in
            self.state = .failed(L("Der Standort ließ sich nicht bestimmen (\(message)). Es gilt der zuletzt bekannte Ort."))
        }
    }

    // MARK: - Speichern

    private func apply(latitude: Double, longitude: Double) {
        state = .idle
        let city = GeoDistance.nearest(to: latitude, longitude, in: PrayerCity.all, maximum: Self.cityRadius) {
            ($0.latitude, $0.longitude)
        }
        // In der Stadt selbst nur der Name, etwas außerhalb „bei …“.
        let name = city.map { city in
            GeoDistance.kilometers(latitude, longitude, city.latitude, city.longitude) <= 10 ? city.name : L("bei \(city.name)")
        }
        // Auf etwa 100 m runden: genauer braucht es für Gebetszeiten nicht.
        let lat = (latitude * 1000).rounded() / 1000, lng = (longitude * 1000).rounded() / 1000
        settings.update {
            $0.prayer.latitude = lat
            $0.prayer.longitude = lng
            $0.prayer.locationName = name ?? L("Aktueller Standort")
            $0.prayer.locationUpdatedAt = .now
        }
    }
}
