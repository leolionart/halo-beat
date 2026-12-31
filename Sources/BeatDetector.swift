import Foundation

private struct Biquad {
    var b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0, z1 = 0.0, z2 = 0.0
    init(cutoff f: Double, rate: Double, highpass: Bool) {
        let w = 2 * Double.pi * f / rate, c = cos(w), al = sin(w) / (2 * 0.7071), a0 = 1 + al
        let k = highpass ? (1 + c) : (1 - c)
        b0 = k / 2 / a0; b1 = (highpass ? -k : k) / a0; b2 = b0
        a1 = -2 * c / a0; a2 = (1 - al) / a0
    }
    mutating func run(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2; z2 = b2 * x - a2 * y
        return y
    }
}

/// Một dải tần: tự cân theo âm lượng, báo khi năng lượng vọt lên.
private struct Band {
    var hp: Biquad, lp: Biquad
    let floor: Double, refractory: Int
    var sum = 0.0, env = 0.0, peak = 0.0, since = 1000
    var recent = [Double](repeating: 0, count: 4)
    var mean = 0.0, dev = 0.0
    var level: Double { peak > 0 ? min(1, env / peak) : 0 }

    init(_ lo: Double, _ hi: Double, rate: Double, floor: Double, refractory: Int) {
        hp = Biquad(cutoff: lo, rate: rate, highpass: true)
        lp = Biquad(cutoff: hi, rate: rate, highpass: false)
        self.floor = floor; self.refractory = refractory
    }
    mutating func feed(_ x: Double) { let y = lp.run(hp.run(x)); sum += y * y }

    /// Gọi mỗi 10 ms. Trả về độ mạnh 0...1 nếu có nhịp.
    mutating func hop(_ n: Int) -> Double? {
        let rms = (sum / Double(n)).squareRoot(); sum = 0
        env = max(rms, env * 0.85)
        peak = max(env, peak * 0.9985, 1e-3)
        let v = env / peak, rise = v - recent.min()!
        recent.removeFirst(); recent.append(v)
        since += 1
        let threshold = max(floor, mean + 1.5 * dev)
        mean += (rise - mean) * 0.01
        dev += (abs(rise - mean) - dev) * 0.01
        guard rms > 3e-4, since >= refractory, rise > threshold else { return nil }
        since = 0
        return min(1, rise / 0.7)
    }
}

enum Beat { case kick(Double), snare(Double) }

final class BeatDetector {
    private var low: Band, high: Band
    private let hop: Int
    private var n = 0
    private(set) var time = 0.0
    var bass: Double { low.level }

    init(rate: Double) {
        hop = Int(rate / 100)
        low = Band(35, 150, rate: rate, floor: 0.22, refractory: 16)
        high = Band(1800, 7000, rate: rate, floor: 0.35, refractory: 14)
    }
    func feed(_ x: Float, onBeat: (Beat) -> Void) {
        low.feed(Double(x)); high.feed(Double(x)); n += 1
        guard n == hop else { return }
        n = 0; time += 0.01
        if let s = low.hop(hop) { onBeat(.kick(s)) }
        if let s = high.hop(hop) { onBeat(.snare(s)) }
    }
}

/// Đổi nhịp thành nấc sáng 1...10: chớp lên khi có nhịp rồi tắt dần.
struct Pulse {
    var value = 0.0
    mutating func hit(_ b: Beat) {
        switch b {
        case .kick(let s): value = max(value, 0.7 + 0.3 * s)
        case .snare(let s): value = max(value, 0.35 + 0.25 * s)
        }
    }
    mutating func decay(_ dt: Double) { value *= exp(-dt / 0.13) }
    func step(bass: Double, cap: Int) -> Int { 1 + Int((Double(cap - 1) * min(1, max(value, bass * 0.25))).rounded()) }
}
