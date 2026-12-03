import Foundation

/// Die fünf Gebete und der Sonnenaufgang (Ende der Fajr-Zeit).
public enum Prayer: String, CaseIterable, Sendable, Hashable, Codable, CodingKeyRepresentable, Identifiable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha

    public var id: String { rawValue }
    /// Sonnenaufgang ist kein Gebet, wird aber angezeigt.
    public var isPrayer: Bool { self != .sunrise }
}

/// Berechnungsmethoden mit ihren Winkeln für Fajr und Isha (Grad unter dem Horizont).
public enum PrayerMethod: String, CaseIterable, Sendable, Hashable, Codable, Identifiable {
    case diyanet, muslimWorldLeague, isna, egypt, ummAlQura, karachi, tehran

    public var id: String { rawValue }

    public var fajrAngle: Double {
        switch self {
        case .diyanet, .muslimWorldLeague, .karachi: 18
        case .isna: 15
        case .egypt: 19.5
        case .ummAlQura: 18.5
        case .tehran: 17.7
        }
    }

    /// Isha als Winkel; `nil`, wenn Isha eine feste Zeit nach Maghrib ist (Umm al-Qura).
    public var ishaAngle: Double? {
        switch self {
        case .diyanet, .muslimWorldLeague: 17
        case .isna: 15
        case .egypt: 17.5
        case .karachi: 18
        case .tehran: 14
        case .ummAlQura: nil
        }
    }

    /// Minuten nach Maghrib, wenn Isha keinen Winkel hat.
    public var ishaMinutesAfterMaghrib: Double { self == .ummAlQura ? 90 : 0 }

    /// Maghrib als Winkel (Teheran: 4,5°), sonst Sonnenuntergang.
    public var maghribAngle: Double? { self == .tehran ? 4.5 : nil }

    /// Feste Korrekturen in Minuten, wie sie die Methode vorsieht (Diyanet: Temkin).
    public var adjustments: [Prayer: Double] {
        switch self {
        case .diyanet: [.sunrise: -7, .dhuhr: 5, .asr: 4, .maghrib: 7]
        case .muslimWorldLeague, .egypt: [.dhuhr: 1]
        case .karachi, .isna: [.dhuhr: 1]
        case .ummAlQura, .tehran: [:]
        }
    }
}

/// Schattenlänge für Asr: Shafi'i/Maliki/Hanbali (1) oder Hanafi (2).
public enum AsrMethod: String, CaseIterable, Sendable, Hashable, Codable {
    case standard, hanafi

    var shadowFactor: Double { self == .hanafi ? 2 : 1 }
}

/// Was gilt, wenn es im Sommer nicht dunkel genug für Fajr bzw. Isha wird (nördlich von etwa 48°).
public enum HighLatitudeRule: String, CaseIterable, Sendable, Hashable, Codable {
    /// Fajr und Isha höchstens ein Siebtel der Nacht vor Sonnenaufgang bzw. nach Sonnenuntergang.
    case seventhOfNight
    /// Höchstens die halbe Nacht.
    case middleOfNight
    /// Anteil der Nacht nach Winkel (Winkel / 60).
    case twilightAngle

    func portion(for angle: Double) -> Double {
        switch self {
        case .seventhOfNight: 1.0 / 7
        case .middleOfNight: 0.5
        case .twilightAngle: angle / 60
        }
    }
}

/// Ort und Regeln für die Berechnung.
public struct PrayerSettings: Sendable, Hashable, Codable {
    public var isEnabled: Bool
    /// Ort über den Ortungsdienst bestimmen. Klappt das nicht, gilt der zuletzt gespeicherte Ort.
    public var usesCurrentLocation: Bool
    /// Wann der Ort zuletzt über den Ortungsdienst bestimmt wurde.
    public var locationUpdatedAt: Date?
    public var locationName: String
    public var latitude: Double
    public var longitude: Double
    public var method: PrayerMethod
    public var asr: AsrMethod
    public var highLatitudeRule: HighLatitudeRule
    /// Mitteilung zu Beginn jeder Gebetszeit.
    public var notifies: Bool
    /// Gebetszeiten in der Zeitleiste von „Tag planen“ zeigen.
    public var showsInDayPlan: Bool
    /// Gebete abhaken können (Dashboard, Menüleiste, Mitteilung).
    public var tracksPrayers: Bool = true
    /// Eigene Korrekturen in Minuten (z. B. um mit dem Kalender der Moschee übereinzustimmen).
    public var offsets: [Prayer: Int]

    public static let standard = PrayerSettings(
        isEnabled: false, usesCurrentLocation: true, locationUpdatedAt: nil, locationName: "", latitude: 0, longitude: 0, method: .diyanet, asr: .standard,
        highLatitudeRule: .seventhOfNight, notifies: false, showsInDayPlan: true, offsets: [:]
    )

    public init(isEnabled: Bool, usesCurrentLocation: Bool = true, locationUpdatedAt: Date? = nil, locationName: String, latitude: Double, longitude: Double, method: PrayerMethod,
                asr: AsrMethod, highLatitudeRule: HighLatitudeRule, notifies: Bool, showsInDayPlan: Bool,
                offsets: [Prayer: Int]) {
        self.isEnabled = isEnabled
        self.usesCurrentLocation = usesCurrentLocation
        self.locationUpdatedAt = locationUpdatedAt
        self.locationName = locationName
        self.latitude = latitude
        self.longitude = longitude
        self.method = method
        self.asr = asr
        self.highLatitudeRule = highLatitudeRule
        self.notifies = notifies
        self.showsInDayPlan = showsInDayPlan
        self.offsets = offsets
    }

    /// Fehlende Schlüssel (neue Optionen) bekommen Standardwerte.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let s = Self.standard
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? s.isEnabled
        usesCurrentLocation = try c.decodeIfPresent(Bool.self, forKey: .usesCurrentLocation) ?? s.usesCurrentLocation
        locationUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .locationUpdatedAt)
        locationName = try c.decodeIfPresent(String.self, forKey: .locationName) ?? s.locationName
        latitude = try c.decodeIfPresent(Double.self, forKey: .latitude) ?? s.latitude
        longitude = try c.decodeIfPresent(Double.self, forKey: .longitude) ?? s.longitude
        method = (try? c.decodeIfPresent(PrayerMethod.self, forKey: .method)) ?? s.method
        asr = (try? c.decodeIfPresent(AsrMethod.self, forKey: .asr)) ?? s.asr
        highLatitudeRule = (try? c.decodeIfPresent(HighLatitudeRule.self, forKey: .highLatitudeRule)) ?? s.highLatitudeRule
        notifies = try c.decodeIfPresent(Bool.self, forKey: .notifies) ?? s.notifies
        showsInDayPlan = try c.decodeIfPresent(Bool.self, forKey: .showsInDayPlan) ?? s.showsInDayPlan
        tracksPrayers = try c.decodeIfPresent(Bool.self, forKey: .tracksPrayers) ?? true
        offsets = (try? c.decodeIfPresent([Prayer: Int].self, forKey: .offsets)) ?? s.offsets
    }

    /// Nur was die Zeiten beeinflusst (für Zwischenspeicher, damit ein neuer Zeitstempel nicht neu rechnen lässt).
    public var calculationKey: [String] {
        [String(latitude), String(longitude), method.rawValue, asr.rawValue, highLatitudeRule.rawValue,
         Prayer.allCases.map { String(offsets[$0] ?? 0) }.joined(separator: ",")]
    }

    /// Ein Ort ist eingetragen (0/0 liegt im Atlantik und zählt als „nicht gesetzt“).
    public var hasLocation: Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude) && !(latitude == 0 && longitude == 0)
    }
}

/// Gebetszeiten eines Tages als Uhrzeiten (`Date`).
public struct PrayerDay: Sendable, Hashable {
    public var date: Date
    public var times: [Prayer: Date]

    public func time(_ prayer: Prayer) -> Date? { times[prayer] }

    /// Das nächste Gebet nach `now` an diesem Tag (ohne Sonnenaufgang).
    public func next(after now: Date) -> (prayer: Prayer, time: Date)? {
        Prayer.allCases.filter(\.isPrayer)
            .compactMap { prayer in times[prayer].map { (prayer, $0) } }
            .first { $0.1 > now }
    }

    /// Das Gebet, dessen Zeit gerade läuft (bis zum nächsten bzw. Fajr bis Sonnenaufgang).
    public func current(at now: Date) -> Prayer? {
        let ordered = Prayer.allCases.compactMap { prayer in times[prayer].map { (prayer, $0) } }
        guard let index = ordered.lastIndex(where: { $0.1 <= now }) else { return nil }
        let prayer = ordered[index].0
        return prayer.isPrayer ? prayer : nil
    }
}

/// Astronomische Berechnung der Gebetszeiten (nach dem verbreiteten Verfahren von PrayTimes.org).
/// Läuft vollständig offline; Ergebnis auf die Minute gerundet.
public enum PrayerCalculator {
    /// Der Gebetstag, zu dem ein Zeitpunkt gehört: von Fajr bis zum nächsten Fajr.
    /// Vor dem heutigen Fajr (z. B. Isha um 0:30) zählt noch der Vortag. Ergebnis: Tagesbeginn dieses Gebetstags.
    public static func prayerDate(for now: Date, settings: PrayerSettings, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        guard let fajr = day(for: now, settings: settings, calendar: calendar).time(.fajr), now < fajr,
              let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else { return today }
        return yesterday
    }

    /// Die Gebete des Gebetstags, in dem `now` liegt (siehe `prayerDate`).
    public static func currentDay(at now: Date, settings: PrayerSettings, calendar: Calendar = .current) -> PrayerDay {
        day(for: prayerDate(for: now, settings: settings, calendar: calendar), settings: settings, calendar: calendar)
    }

    /// Nächster Zeitpunkt nach `now`, an dem sich etwas ändert: ein Gebet beginnt oder der nächste Gebetstag (Fajr).
    public static func nextChange(after now: Date, settings: PrayerSettings, calendar: Calendar = .current) -> Date? {
        let current = currentDay(at: now, settings: settings, calendar: calendar)
        let following = calendar.date(byAdding: .day, value: 1, to: current.date).map { day(for: $0, settings: settings, calendar: calendar) }
        let times = Prayer.allCases.compactMap { current.time($0) } + [following?.time(.fajr)].compactMap { $0 }
        return times.filter { $0 > now }.min()
    }

    public static func day(for date: Date, settings: PrayerSettings, calendar: Calendar = .current) -> PrayerDay {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 2000, month = components.month ?? 1, dayNumber = components.day ?? 1
        let lat = settings.latitude, lng = settings.longitude
        let method = settings.method

        // Julianisches Datum, bezogen auf den Längengrad.
        let jDate = julian(year: year, month: month, day: dayNumber) - lng / (15 * 24)

        // Startwerte (Stunden, Ortszeit nach Sonnenstand) und eine Verfeinerung.
        var t: [Prayer: Double] = [.fajr: 5, .sunrise: 6, .dhuhr: 12, .asr: 13, .maghrib: 18, .isha: 18]
        var maghribAngleTime = 18.0
        for _ in 0..<2 {
            func portion(_ hours: Double) -> Double { hours / 24 }
            let fajr = sunAngleTime(method.fajrAngle, jd: jDate + portion(t[.fajr]!), lat: lat, ccw: true)
            let sunrise = sunAngleTime(0.833, jd: jDate + portion(t[.sunrise]!), lat: lat, ccw: true)
            let dhuhr = midDay(jDate + portion(t[.dhuhr]!))
            let asr = asrTime(settings.asr.shadowFactor, jd: jDate + portion(t[.asr]!), lat: lat)
            let sunset = sunAngleTime(0.833, jd: jDate + portion(t[.maghrib]!), lat: lat, ccw: false)
            let maghrib = method.maghribAngle.map { sunAngleTime($0, jd: jDate + portion(maghribAngleTime), lat: lat, ccw: false) } ?? sunset
            maghribAngleTime = maghrib.isFinite ? maghrib : sunset
            let isha = method.ishaAngle.map { sunAngleTime($0, jd: jDate + portion(t[.isha]!), lat: lat, ccw: false) }
                ?? sunset + method.ishaMinutesAfterMaghrib / 60
            t = [.fajr: fajr, .sunrise: sunrise, .dhuhr: dhuhr, .asr: asr, .maghrib: maghrib, .isha: isha]
            // Für die nächste Runde nur gültige Werte als Startwert behalten.
            for (key, value) in t where !value.isFinite { t[key] = key == .fajr ? 4 : 21 }
        }

        // Erneut rechnen, um ungültige Fajr/Isha (Sommer im Norden) zu erkennen.
        let sunrise = sunAngleTime(0.833, jd: jDate + (t[.sunrise] ?? 6) / 24, lat: lat, ccw: true)
        let sunset = sunAngleTime(0.833, jd: jDate + (t[.maghrib] ?? 18) / 24, lat: lat, ccw: false)
        var fajr = sunAngleTime(method.fajrAngle, jd: jDate + (t[.fajr] ?? 5) / 24, lat: lat, ccw: true)
        var isha = method.ishaAngle.map { sunAngleTime($0, jd: jDate + (t[.isha] ?? 19) / 24, lat: lat, ccw: false) }
            ?? sunset + method.ishaMinutesAfterMaghrib / 60

        // Regel für hohe Breiten: Fajr/Isha höchstens einen Anteil der Nacht vom Sonnenauf- bzw. -untergang entfernt.
        if sunrise.isFinite, sunset.isFinite {
            let night = timeDiff(sunset, sunrise)
            let fajrLimit = settings.highLatitudeRule.portion(for: method.fajrAngle) * night
            if !fajr.isFinite || timeDiff(fajr, sunrise) > fajrLimit { fajr = sunrise - fajrLimit }
            if let angle = method.ishaAngle {
                let ishaLimit = settings.highLatitudeRule.portion(for: angle) * night
                if !isha.isFinite || timeDiff(sunset, isha) > ishaLimit { isha = sunset + ishaLimit }
            }
        }
        t[.fajr] = fajr
        t[.sunrise] = sunrise
        t[.isha] = isha
        if method.maghribAngle == nil { t[.maghrib] = sunset }

        // Stunden (Sonnenzeit am Längengrad) → UTC → Datum. Die Sommerzeit ergibt sich damit von selbst.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let midnightUTC = utc.date(from: DateComponents(year: year, month: month, day: dayNumber)) ?? date
        var times: [Prayer: Date] = [:]
        for prayer in Prayer.allCases {
            guard let hours = t[prayer], hours.isFinite else { continue }
            let minutes = (hours - lng / 15) * 60 + (method.adjustments[prayer] ?? 0) + Double(settings.offsets[prayer] ?? 0)
            times[prayer] = midnightUTC.addingTimeInterval(minutes.rounded() * 60)
        }
        return PrayerDay(date: calendar.startOfDay(for: date), times: times)
    }

    // MARK: - Astronomie

    private static func julian(year: Int, month: Int, day: Int) -> Double {
        var y = Double(year), m = Double(month)
        if m <= 2 { y -= 1; m += 12 }
        let a = (y / 100).rounded(.down)
        let b = 2 - a + (a / 4).rounded(.down)
        return (365.25 * (y + 4716)).rounded(.down) + (30.6001 * (m + 1)).rounded(.down) + Double(day) + b - 1524.5
    }

    /// Deklination der Sonne und Zeitgleichung.
    private static func sunPosition(_ jd: Double) -> (declination: Double, equation: Double) {
        let d = jd - 2_451_545.0
        let g = fixAngle(357.529 + 0.98560028 * d)
        let q = fixAngle(280.459 + 0.98564736 * d)
        let l = fixAngle(q + 1.915 * sin(deg: g) + 0.020 * sin(deg: 2 * g))
        let e = 23.439 - 0.00000036 * d
        let ra = atan2(deg: cos(deg: e) * sin(deg: l), cos(deg: l)) / 15
        let equation = q / 15 - fixHour(ra)
        let declination = asin(deg: sin(deg: e) * sin(deg: l))
        return (declination, equation)
    }

    private static func midDay(_ jd: Double) -> Double {
        fixHour(12 - sunPosition(jd).equation)
    }

    /// Zeitpunkt, zu dem die Sonne `angle` Grad unter dem Horizont steht (vor bzw. nach Mittag). NaN, wenn nie.
    private static func sunAngleTime(_ angle: Double, jd: Double, lat: Double, ccw: Bool) -> Double {
        let declination = sunPosition(jd).declination
        let noon = midDay(jd)
        let cosine = (-sin(deg: angle) - sin(deg: declination) * sin(deg: lat)) / (cos(deg: declination) * cos(deg: lat))
        guard (-1...1).contains(cosine) else { return .nan }
        let hours = acos(deg: cosine) / 15
        return noon + (ccw ? -hours : hours)
    }

    private static func asrTime(_ factor: Double, jd: Double, lat: Double) -> Double {
        let declination = sunPosition(jd).declination
        let angle = -atan(deg: 1 / (factor + tan(deg: abs(lat - declination))))
        return sunAngleTime(angle, jd: jd, lat: lat, ccw: false)
    }

    /// Stunden von `from` bis `to`, über Mitternacht hinweg.
    private static func timeDiff(_ from: Double, _ to: Double) -> Double { fixHour(to - from) }

    private static func fixAngle(_ a: Double) -> Double { a - 360 * (a / 360).rounded(.down) }
    private static func fixHour(_ a: Double) -> Double { a - 24 * (a / 24).rounded(.down) }
    private static func sin(deg: Double) -> Double { Foundation.sin(deg * .pi / 180) }
    private static func cos(deg: Double) -> Double { Foundation.cos(deg * .pi / 180) }
    private static func tan(deg: Double) -> Double { Foundation.tan(deg * .pi / 180) }
    private static func asin(deg x: Double) -> Double { Foundation.asin(x) * 180 / .pi }
    private static func acos(deg x: Double) -> Double { Foundation.acos(x) * 180 / .pi }
    private static func atan(deg x: Double) -> Double { Foundation.atan(x) * 180 / .pi }
    private static func atan2(deg y: Double, _ x: Double) -> Double { Foundation.atan2(y, x) * 180 / .pi }
}

/// Entfernungen auf der Erdoberfläche (Haversine), z. B. um einen Standort der nächsten bekannten Stadt zuzuordnen.
public enum GeoDistance {
    public static func kilometers(_ lat1: Double, _ lng1: Double, _ lat2: Double, _ lng2: Double) -> Double {
        let radians = Double.pi / 180
        let dLat = (lat2 - lat1) * radians, dLng = (lng2 - lng1) * radians
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * radians) * cos(lat2 * radians) * sin(dLng / 2) * sin(dLng / 2)
        return 6371 * 2 * atan2(a.squareRoot(), (1 - a).squareRoot())
    }

    /// Der nächste Ort aus `places` innerhalb von `maximum` Kilometern.
    public static func nearest<Place>(to latitude: Double, _ longitude: Double, in places: [Place], maximum: Double,
                                      coordinates: (Place) -> (Double, Double)) -> Place? {
        places
            .map { place -> (Place, Double) in
                let (lat, lng) = coordinates(place)
                return (place, kilometers(latitude, longitude, lat, lng))
            }
            .filter { $0.1 <= maximum }
            .min { $0.1 < $1.1 }?.0
    }
}
