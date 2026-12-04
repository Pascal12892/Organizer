import Foundation

/// Orte zur schnellen Auswahl. Organizer hat keinen Internetzugang, darum keine Ortssuche –
/// andere Orte lassen sich mit Breiten- und Längengrad eintragen.
struct PrayerCity: Identifiable, Hashable {
    let name: String
    let latitude: Double
    let longitude: Double

    var id: String { name }

    static let all: [PrayerCity] = [
        .init(name: "Aachen", latitude: 50.7753, longitude: 6.0839),
        .init(name: "Augsburg", latitude: 48.3705, longitude: 10.8978),
        .init(name: "Berlin", latitude: 52.5200, longitude: 13.4050),
        .init(name: "Bielefeld", latitude: 52.0302, longitude: 8.5325),
        .init(name: "Bochum", latitude: 51.4818, longitude: 7.2162),
        .init(name: "Bonn", latitude: 50.7374, longitude: 7.0982),
        .init(name: "Braunschweig", latitude: 52.2689, longitude: 10.5268),
        .init(name: "Bremen", latitude: 53.0793, longitude: 8.8017),
        .init(name: "Chemnitz", latitude: 50.8278, longitude: 12.9214),
        .init(name: "Darmstadt", latitude: 49.8728, longitude: 8.6512),
        .init(name: "Dortmund", latitude: 51.5136, longitude: 7.4653),
        .init(name: "Dresden", latitude: 51.0504, longitude: 13.7373),
        .init(name: "Duisburg", latitude: 51.4344, longitude: 6.7623),
        .init(name: "Düsseldorf", latitude: 51.2277, longitude: 6.7735),
        .init(name: "Erfurt", latitude: 50.9848, longitude: 11.0299),
        .init(name: "Essen", latitude: 51.4556, longitude: 7.0116),
        .init(name: "Frankfurt am Main", latitude: 50.1109, longitude: 8.6821),
        .init(name: "Freiburg im Breisgau", latitude: 47.9990, longitude: 7.8421),
        .init(name: "Gelsenkirchen", latitude: 51.5177, longitude: 7.0857),
        .init(name: "Hamburg", latitude: 53.5511, longitude: 9.9937),
        .init(name: "Hannover", latitude: 52.3759, longitude: 9.7320),
        .init(name: "Heidelberg", latitude: 49.3988, longitude: 8.6724),
        .init(name: "Karlsruhe", latitude: 49.0069, longitude: 8.4037),
        .init(name: "Kassel", latitude: 51.3127, longitude: 9.4797),
        .init(name: "Kiel", latitude: 54.3233, longitude: 10.1228),
        .init(name: "Koblenz", latitude: 50.3569, longitude: 7.5890),
        .init(name: "Köln", latitude: 50.9375, longitude: 6.9603),
        .init(name: "Leipzig", latitude: 51.3397, longitude: 12.3731),
        .init(name: "Ludwigshafen", latitude: 49.4774, longitude: 8.4452),
        .init(name: "Mainz", latitude: 49.9929, longitude: 8.2473),
        .init(name: "Mannheim", latitude: 49.4875, longitude: 8.4660),
        .init(name: "Mönchengladbach", latitude: 51.1805, longitude: 6.4428),
        .init(name: "München", latitude: 48.1351, longitude: 11.5820),
        .init(name: "Münster", latitude: 51.9607, longitude: 7.6261),
        .init(name: "Nürnberg", latitude: 49.4521, longitude: 11.0767),
        .init(name: "Offenbach am Main", latitude: 50.0956, longitude: 8.7761),
        .init(name: "Osnabrück", latitude: 52.2799, longitude: 8.0472),
        .init(name: "Potsdam", latitude: 52.3906, longitude: 13.0645),
        .init(name: "Regensburg", latitude: 49.0134, longitude: 12.1016),
        .init(name: "Rostock", latitude: 54.0924, longitude: 12.0991),
        .init(name: "Saarbrücken", latitude: 49.2402, longitude: 6.9969),
        .init(name: "Stuttgart", latitude: 48.7758, longitude: 9.1829),
        .init(name: "Trier", latitude: 49.7490, longitude: 6.6371),
        .init(name: "Ulm", latitude: 48.4011, longitude: 9.9876),
        .init(name: "Wiesbaden", latitude: 50.0782, longitude: 8.2398),
        .init(name: "Wuppertal", latitude: 51.2562, longitude: 7.1508),
        .init(name: "Würzburg", latitude: 49.7913, longitude: 9.9534),
        .init(name: "Amsterdam", latitude: 52.3676, longitude: 4.9041),
        .init(name: "Brüssel", latitude: 50.8503, longitude: 4.3517),
        .init(name: "Istanbul", latitude: 41.0082, longitude: 28.9784),
        .init(name: "London", latitude: 51.5072, longitude: -0.1276),
        .init(name: "Mekka", latitude: 21.3891, longitude: 39.8579),
        .init(name: "Medina", latitude: 24.5247, longitude: 39.5692),
        .init(name: "Paris", latitude: 48.8566, longitude: 2.3522),
        .init(name: "Wien", latitude: 48.2082, longitude: 16.3738),
        .init(name: "Zürich", latitude: 47.3769, longitude: 8.5417),
    ]
}
