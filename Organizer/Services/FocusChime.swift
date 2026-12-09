import AppKit

/// Helles „Ding“ wie bei einer Tischklingel an der Rezeption, beim Wechsel zwischen Fokus und Pause.
/// Der Klang wird beim ersten Abspielen berechnet (keine Audiodatei, keine Lizenzfragen): ein kurzer
/// metallischer Anschlag mit wenigen nicht harmonischen Teiltönen, leicht schwebend, der rasch ausklingt.
@MainActor
final class FocusChime {
    /// Pause beginnt: heller Ton. Fokus beginnt wieder: dieselbe Klingel etwas tiefer.
    enum Kind { case breakStarts, focusStarts }

    private var sounds: [Kind: NSSound] = [:]

    func play(_ kind: Kind) {
        let sound = sounds[kind] ?? NSSound(data: Self.wav(fundamental: kind == .breakStarts ? 2093 : 1568)).map { sound in
            sounds[kind] = sound
            return sound
        }
        guard let sound else { return }
        sound.stop()
        sound.play()
    }

    /// Mono-WAV (16 Bit, 44,1 kHz) mit dem Klingelton.
    nonisolated static func wav(fundamental: Double, seconds: Double = 2.2) -> Data {
        let rate = 44_100.0
        let count = Int(rate * seconds)
        // Teiltöne einer Tischklingel: Frequenzverhältnis, Lautstärke, Ausklingzeit in Sekunden.
        let partials: [(ratio: Double, gain: Double, decay: Double)] = [
            (1.0, 1.0, 1.1), (2.32, 0.5, 0.6), (4.25, 0.25, 0.3), (6.63, 0.12, 0.15),
        ]
        var values = [Double](repeating: 0, count: count)
        for i in 0..<count {
            let t = Double(i) / rate
            let attack = 1 - exp(-t / 0.002)                 // kurzer, klarer Anschlag ohne Knacken
            let fadeOut = min((seconds - t) / 0.3, 1)        // sauberes Ende
            var value = 0.0
            for p in partials {
                let f = fundamental * p.ratio
                // Zweite, um 3 Hz verstimmte Schwingung: das leichte Schweben einer echten Klingel.
                value += p.gain * exp(-t / p.decay) * (sin(2 * .pi * f * t) + 0.4 * sin(2 * .pi * (f + 3) * t))
            }
            values[i] = value * attack * fadeOut
        }
        // Auf eine angenehme, gleichbleibende Spitze bringen.
        let peak = values.reduce(0) { max($0, abs($1)) }
        let samples = values.map { Int16(($0 / max(peak, 1e-9) * 0.6) * 32_767) }
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = count * 2
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + bytes))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate) * 2); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(bytes))
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }
}
