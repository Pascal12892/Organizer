import Foundation
import Testing
@testable import OrganizerCore

@Suite("Gebetszeiten")
struct PrayerTests {
    let berlinZone = TimeZone(identifier: "Europe/Berlin")!
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = berlinZone
        return calendar
    }
    func settings(_ method: PrayerMethod = .muslimWorldLeague, asr: AsrMethod = .standard,
                  lat: Double = 52.52, lng: Double = 13.405) -> PrayerSettings {
        var s = PrayerSettings.standard
        s.isEnabled = true
        s.latitude = lat
        s.longitude = lng
        s.method = method
        s.asr = asr
        return s
    }
    func clock(_ date: Date?) -> String {
        guard let date else { return "–" }
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour!, c.minute!)
    }
    func minutes(_ date: Date?) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date!)
        return c.hour! * 60 + c.minute!
    }
    func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    /// Sonnenauf- und -untergang in Berlin (Sommer- und Winteranfang), auf ±3 Minuten.
    @Test func berlinSunriseAndSunset() {
        let summer = PrayerCalculator.day(for: day(2026, 6, 21), settings: settings(), calendar: calendar)
        #expect(abs(minutes(summer.time(.sunrise)) - (4 * 60 + 43)) <= 3, "Sonnenaufgang \(clock(summer.time(.sunrise)))")
        #expect(abs(minutes(summer.time(.maghrib)) - (21 * 60 + 33)) <= 3, "Sonnenuntergang \(clock(summer.time(.maghrib)))")
        #expect(abs(minutes(summer.time(.dhuhr)) - (13 * 60 + 9)) <= 3, "Dhuhr \(clock(summer.time(.dhuhr)))")

        let winter = PrayerCalculator.day(for: day(2026, 12, 21), settings: settings(), calendar: calendar)
        #expect(abs(minutes(winter.time(.sunrise)) - (8 * 60 + 15)) <= 3, "Sonnenaufgang \(clock(winter.time(.sunrise)))")
        #expect(abs(minutes(winter.time(.maghrib)) - (15 * 60 + 54)) <= 3, "Sonnenuntergang \(clock(winter.time(.maghrib)))")
    }

    @Test func timesAreInOrder() {
        for month in 1...12 {
            let result = PrayerCalculator.day(for: day(2026, month, 15), settings: settings(.diyanet), calendar: calendar)
            let ordered = Prayer.allCases.map { result.time($0) }
            #expect(ordered.allSatisfy { $0 != nil }, "Monat \(month)")
            let dates = ordered.compactMap { $0 }
            #expect(dates == dates.sorted(), "Monat \(month): \(dates.map(clock))")
        }
    }

    /// Im Juni wird es in Berlin nicht 18° dunkel – die Sommerregel setzt Fajr auf ein Siebtel der Nacht.
    @Test func highLatitudeRule() throws {
        let result = PrayerCalculator.day(for: day(2026, 6, 21), settings: settings(), calendar: calendar)
        let sunrise = try #require(result.time(.sunrise)), fajr = try #require(result.time(.fajr))
        let sunset = try #require(result.time(.maghrib)), isha = try #require(result.time(.isha))
        let night = sunrise.addingTimeInterval(86_400).timeIntervalSince(sunset)
        #expect(abs(sunrise.timeIntervalSince(fajr) - night / 7) <= 90)
        #expect(abs(isha.timeIntervalSince(sunset) - night / 7) <= 90)

        // Im Winter greift die Regel nicht: Fajr ist der Beginn der astronomischen Dämmerung (Berlin ≈ 06:06).
        let winter = PrayerCalculator.day(for: day(2026, 12, 21), settings: settings(), calendar: calendar)
        #expect(abs(minutes(winter.time(.fajr)) - (6 * 60 + 6)) <= 3, "Fajr \(clock(winter.time(.fajr)))")
    }

    @Test func hanafiAsrIsLater() {
        let standard = PrayerCalculator.day(for: day(2026, 3, 20), settings: settings(), calendar: calendar)
        let hanafi = PrayerCalculator.day(for: day(2026, 3, 20), settings: settings(asr: .hanafi), calendar: calendar)
        let difference = hanafi.time(.asr)!.timeIntervalSince(standard.time(.asr)!)
        #expect(difference > 30 * 60 && difference < 90 * 60)
    }

    @Test func methodSpecifics() {
        let date = day(2026, 3, 20)
        let umm = PrayerCalculator.day(for: date, settings: settings(.ummAlQura), calendar: calendar)
        #expect(umm.time(.isha)!.timeIntervalSince(umm.time(.maghrib)!) == 90 * 60)

        let mwl = PrayerCalculator.day(for: date, settings: settings(), calendar: calendar)
        let diyanet = PrayerCalculator.day(for: date, settings: settings(.diyanet), calendar: calendar)
        #expect(diyanet.time(.maghrib)!.timeIntervalSince(mwl.time(.maghrib)!) == 7 * 60)
        #expect(diyanet.time(.sunrise)!.timeIntervalSince(mwl.time(.sunrise)!) == -7 * 60)

        var shifted = settings()
        shifted.offsets = [.isha: 5]
        let withOffset = PrayerCalculator.day(for: date, settings: shifted, calendar: calendar)
        #expect(withOffset.time(.isha)!.timeIntervalSince(mwl.time(.isha)!) == 5 * 60)
    }

    @Test func nextAndCurrentPrayer() {
        let result = PrayerCalculator.day(for: day(2026, 3, 20), settings: settings(), calendar: calendar)
        let afterDhuhr = result.time(.dhuhr)!.addingTimeInterval(60)
        #expect(result.next(after: afterDhuhr)?.prayer == .asr)
        #expect(result.current(at: afterDhuhr) == .dhuhr)
        // Zwischen Sonnenaufgang und Dhuhr läuft keine Gebetszeit.
        #expect(result.current(at: result.time(.sunrise)!.addingTimeInterval(60)) == nil)
        #expect(result.next(after: result.time(.isha)!.addingTimeInterval(60)) == nil)
    }

    @Test func decodesAndValidatesSettings() throws {
        let decoded = try JSONDecoder().decode(PrayerSettings.self, from: Data(#"{"isEnabled": true, "latitude": 48.1, "longitude": 11.6}"#.utf8))
        #expect(decoded.method == .diyanet)
        #expect(decoded.hasLocation)
        #expect(!PrayerSettings.standard.hasLocation)
        let roundTrip = try JSONDecoder().decode(PrayerSettings.self, from: JSONEncoder().encode(settings()))
        #expect(roundTrip == settings())
    }
}

@Suite("Entfernungen")
struct GeoDistanceTests {
    @Test func distanceAndNearestPlace() {
        // Köln – Düsseldorf: etwa 34 km Luftlinie
        let km = GeoDistance.kilometers(50.9375, 6.9603, 51.2277, 6.7735)
        #expect(abs(km - 34.5) < 2)
        let places = [("Köln", 50.9375, 6.9603), ("Düsseldorf", 51.2277, 6.7735)]
        // Leverkusen liegt näher an Köln
        #expect(GeoDistance.nearest(to: 51.0459, 7.0192, in: places, maximum: 30) { ($0.1, $0.2) }?.0 == "Köln")
        // Mitten in der Eifel ist keine Stadt in 30 km Nähe
        #expect(GeoDistance.nearest(to: 50.35, 6.55, in: places, maximum: 30) { ($0.1, $0.2) } == nil)
    }
}

@Suite("Gebete abhaken")
struct PrayerLogTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }
    func day(_ d: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: d, hour: hour))!
    }

    @Test func togglesPerDay() {
        var log = PrayerLog()
        log.toggle(.fajr, on: day(30, hour: 6), calendar: calendar)
        log.set(.dhuhr, done: true, on: day(30), calendar: calendar)
        log.set(.sunrise, done: true, on: day(30), calendar: calendar)
        #expect(log.isDone(.fajr, on: day(30, hour: 23), calendar: calendar))
        #expect(!log.isDone(.fajr, on: day(29), calendar: calendar))
        #expect(!log.isDone(.sunrise, on: day(30), calendar: calendar))
        #expect(log.count(on: day(30), calendar: calendar) == 2)
        log.toggle(.fajr, on: day(30), calendar: calendar)
        log.set(.dhuhr, done: false, on: day(30), calendar: calendar)
        #expect(log.days.isEmpty)
    }

    @Test func countsAndStreak() throws {
        var log = PrayerLog()
        let all: [Prayer] = [.fajr, .dhuhr, .asr, .maghrib, .isha]
        for d in 27...29 { for prayer in all { log.set(prayer, done: true, on: day(d), calendar: calendar) } }
        log.set(.fajr, done: true, on: day(30), calendar: calendar)
        let week = DateInterval(start: day(23, hour: 0), end: day(30, hour: 0))
        #expect(log.count(in: week, calendar: calendar) == 15)
        // Heute noch nicht vollständig: zählt ab gestern.
        #expect(log.streak(until: day(30), calendar: calendar) == 3)
        for prayer in all { log.set(prayer, done: true, on: day(30), calendar: calendar) }
        #expect(log.streak(until: day(30), calendar: calendar) == 4)

        let decoded = try JSONDecoder().decode(PrayerLog.self, from: JSONEncoder().encode(log))
        #expect(decoded == log)
    }
}

@Suite("Gebetstag von Fajr bis Fajr")
struct PrayerDayBoundaryTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }
    var settings: PrayerSettings {
        var s = PrayerSettings.standard
        s.isEnabled = true
        s.latitude = 50.9375
        s.longitude = 6.9603
        s.method = .diyanet
        return s
    }
    func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))!
    }

    @Test func ishaAfterMidnightBelongsToPreviousDay() throws {
        // Köln, Dezember: Fajr gegen 6:15
        let fajr = try #require(PrayerCalculator.day(for: at(3, 12), settings: settings, calendar: calendar).time(.fajr))
        #expect(PrayerCalculator.prayerDate(for: at(3, 0, 30), settings: settings, calendar: calendar) == at(2, 0))
        #expect(PrayerCalculator.prayerDate(for: fajr.addingTimeInterval(-60), settings: settings, calendar: calendar) == at(2, 0))
        #expect(PrayerCalculator.prayerDate(for: fajr, settings: settings, calendar: calendar) == at(3, 0))
        #expect(PrayerCalculator.prayerDate(for: at(3, 23, 50), settings: settings, calendar: calendar) == at(3, 0))

        // Um 0:30 läuft noch Isha von gestern, und es lässt sich gestern abhaken.
        let night = PrayerCalculator.currentDay(at: at(3, 0, 30), settings: settings, calendar: calendar)
        #expect(night.date == at(2, 0))
        #expect(night.current(at: at(3, 0, 30)) == .isha)
        var log = PrayerLog()
        log.set(.isha, done: true, on: night.date, calendar: calendar)
        #expect(log.isDone(.isha, on: at(2, 20), calendar: calendar))
        #expect(!log.isDone(.isha, on: at(3, 20), calendar: calendar))
    }

    @Test func nextChangeIsNextPrayerOrFajr() throws {
        let today = PrayerCalculator.day(for: at(3, 12), settings: settings, calendar: calendar)
        let tomorrowFajr = try #require(PrayerCalculator.day(for: at(4, 12), settings: settings, calendar: calendar).time(.fajr))
        #expect(PrayerCalculator.nextChange(after: at(3, 0, 30), settings: settings, calendar: calendar) == today.time(.fajr))
        #expect(PrayerCalculator.nextChange(after: at(3, 12, 0), settings: settings, calendar: calendar) == today.time(.dhuhr).flatMap { $0 > at(3, 12) ? $0 : nil } ?? today.time(.asr))
        #expect(PrayerCalculator.nextChange(after: at(3, 23, 0), settings: settings, calendar: calendar) == tomorrowFajr)
    }
}
