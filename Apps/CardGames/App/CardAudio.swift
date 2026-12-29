import AVFoundation

/// Original short foley, synthesized once per effect. Filtered noise models
/// paper brushing the felt, with a damped low impact when the cards land.
enum CardSound: CaseIterable, Sendable {
    case tick, brush, deal, land, heavy, pass, muted, turn, win

    private var duration: Double {
        switch self {
        case .tick, .brush, .pass: 0.045
        case .land, .heavy, .muted: 0.105
        case .turn: 0.125
        case .deal, .win: 0.235
        }
    }

    func sample() -> Data {
        let rate = 22_050
        let count = Int(Double(rate) * duration)
        var data = Data()
        func word(_ n: Int, _ bytes: Int) {
            for i in 0..<bytes { data.append(UInt8(truncatingIfNeeded: n >> (8 * i))) }
        }
        data.append(contentsOf: "RIFF".utf8)
        word(36 + 2 * count, 4)
        data.append(contentsOf: "WAVEfmt ".utf8)
        word(16, 4); word(1, 2); word(1, 2)
        word(rate, 4); word(2 * rate, 4); word(2, 2); word(16, 2)
        data.append(contentsOf: "data".utf8)
        word(2 * count, 4)
        var seed: UInt32 = 73
        var low = 0.0, high = 0.0
        for i in 0..<count {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let noise = Double(seed) / Double(UInt32.max) * 2 - 1
            low += (noise - low) * 0.09
            high += (noise - high) * 0.62
            let paper = high - low
            let t = Double(i) / Double(rate)
            let phase = 2 * Double.pi * t
            let value: Double
            switch self {
            case .tick: value = (paper + sin(phase * 820) * 0.35) * exp(-145 * t)
            case .brush: value = paper * 0.55 * sin(.pi * t / duration)
            case .deal:
                let flick = t.truncatingRemainder(dividingBy: 0.043)
                value = (paper * 0.8 + low) * exp(-60 * flick)
            case .land, .heavy:
                let impact = self == .heavy ? 128.0 : 216.0
                value = paper * exp(-85 * t) + (low + 0.72 * sin(phase * impact)) * exp(-48 * t)
            case .pass: value = (low + 0.22 * sin(phase * 320)) * exp(-90 * t)
            case .muted: value = (low + 0.42 * sin(phase * 150)) * exp(-38 * t)
            case .turn: value = 0.42 * sin(phase * 740) * exp(-34 * t)
            case .win: value = (sin(phase * 880) + 0.34 * sin(phase * 1320)) * 0.4 * exp(-16 * t)
            }
            let fade = min(1, t * 1000, (duration - t) * 180)
            word(Int(7200 * value * fade), 2)
        }
        return data
    }
}

actor CardAudio {
    private var players = [CardSound: AVAudioPlayer]()

    func play(_ sound: CardSound) {
        if players[sound] == nil {
            // Respect Silent Mode and let other apps keep playing their audio.
            if players.isEmpty {
                guard (try? AVAudioSession.sharedInstance().setCategory(.ambient)) != nil else { return }
            }
            players[sound] = try? AVAudioPlayer(data: sound.sample())
        }
        players[sound]?.currentTime = 0
        players[sound]?.play()
    }
}
