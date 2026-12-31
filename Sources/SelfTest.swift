import Foundation

/// Nhạc mẫu: trống bass mỗi phách, snare phách 2 và 4, hi-hat, bè bass và hợp âm nền.
func synth(bpm: Double, seconds: Double, rate: Double, gain: Double, drums: Bool = true) -> [Float] {
    var g = SystemRandomNumberGenerator()
    let beat = 60 / bpm
    return (0..<Int(seconds * rate)).map { i in
        let t = Double(i) / rate, k = t.truncatingRemainder(dividingBy: beat), n = Int(t / beat)
        let noise = Double.random(in: -1...1, using: &g)
        var x = 0.12 * sin(2 * .pi * 55 * t) + 0.05 * (sin(2 * .pi * 220 * t) + sin(2 * .pi * 330 * t))
        if drums {
            x += 0.6 * exp(-k / 0.09) * sin(2 * .pi * (50 * k + 4 * (1 - exp(-k / 0.03))))
            if n % 2 == 1 { x += 0.3 * exp(-k / 0.06) * noise }
            x += 0.04 * exp(-t.truncatingRemainder(dividingBy: beat / 2) / 0.02) * noise
        }
        return Float(x * gain)
    }
}

func writeWav(_ s: [Float], rate: Int, to path: String) throws {
    var d = Data()
    func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
    func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
    d.append(Data("RIFF".utf8)); u32(36 + s.count * 2); d.append(Data("WAVEfmt ".utf8))
    u32(16); u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
    d.append(Data("data".utf8)); u32(s.count * 2)
    for x in s { u16(Int(UInt16(bitPattern: Int16(max(-1, min(1, x)) * 32767)))) }
    try d.write(to: URL(fileURLWithPath: path))
}

func selfTest() -> Bool {
    var ok = true
    func kicks(_ s: [Float], _ rate: Double) -> [Double] {
        let d = BeatDetector(rate: rate); var out: [Double] = []
        for x in s { d.feed(x) { if case .kick = $0 { out.append(d.time) } } }
        return out
    }
    for (bpm, rate, gain) in [(90.0, 48000.0, 1.0), (120, 96000, 1), (128, 44100, 0.02), (174, 48000, 0.5)] {
        let got = kicks(synth(bpm: bpm, seconds: 15, rate: rate, gain: gain), rate)
        let want = stride(from: 0, to: 15, by: 60 / bpm).map { $0 }
        let late = want.compactMap { w in got.first { $0 >= w - 0.001 && $0 < w + 0.06 }.map { $0 - w } }
        let extra = got.count - late.count
        let pass = Double(late.count) >= 0.95 * Double(want.count) && Double(extra) <= 0.05 * Double(want.count)
        ok = ok && pass
        print("\(pass ? "ĐẠT" : "HỎNG") \(Int(bpm)) BPM, \(Int(rate)) Hz, âm lượng \(gain): bắt \(late.count)/\(want.count), thừa \(extra), trễ TB \(Int(1000 * late.reduce(0, +) / Double(max(1, late.count)))) ms")
    }
    let hum = kicks(synth(bpm: 120, seconds: 10, rate: 48000, gain: 1, drums: false), 48000).count
    let quiet = kicks([Float](repeating: 0, count: 480000), 48000).count
    let pass = hum <= 1 && quiet == 0
    print("\(pass ? "ĐẠT" : "HỎNG") bass ngân đều: \(hum) nhịp, im lặng: \(quiet) nhịp")
    return moodTest() && ok && pass
}

private func moodTest() -> Bool {
    func settle(_ paint: (Int, Int) -> (r: Int, g: Int, b: Int)) -> (ScreenMood, late: Int, smooth: Bool) {
        var px = [UInt8](repeating: 255, count: 64 * 36 * 4)
        for y in 0..<36 { for x in 0..<64 {
            let c = paint(x, y), i = (y * 64 + x) * 4
            px[i] = UInt8(c.b); px[i + 1] = UInt8(c.g); px[i + 2] = UInt8(c.r)
        } }
        var m = ScreenMood(neutral: 5, step: 1, ring: 1, maxStep: 8), late = 0, smooth = true
        for i in 0..<100 {
            let old = m.step
            m.feed(px, stride: 256, dt: 0.2)
            if m.tick(dt: 0.2) != nil, i > 60 { late += 1 }
            smooth = smooth && abs(m.step - old) <= 1
        }
        return (m, late, smooth)
    }
    let black = settle { _, _ in (0, 0, 0) }, white = settle { _, _ in (255, 255, 255) }
    let warm = settle { _, _ in (230, 150, 70) }, cool = settle { _, _ in (70, 150, 230) }
    let bottom = settle { _, y in y >= 27 ? (240, 240, 240) : (30, 30, 30) }
    let top = settle { _, y in y < 9 ? (240, 240, 240) : (30, 30, 30) }
    var ok = true
    func expect(_ name: String, _ v: Bool) { print("\(v ? "ĐẠT" : "HỎNG") \(name)"); ok = ok && v }
    expect("màn đen: sáng \(black.0.step), màn trắng: sáng \(white.0.step)", black.0.step == 1 && white.0.step == 8)
    expect("hình ấm: màu \(warm.0.colour), trắng: \(white.0.colour), hình lạnh: \(cool.0.colour)", warm.0.colour < 5 && white.0.colour == 5 && cool.0.colour > 5)
    expect("dưới sáng: vòng 360°, trên sáng: vòng 270°", bottom.0.ring == 2 && top.0.ring == 1)
    // Trang trắng, có một góc màu cam: màu vẫn phải kéo đèn về phía ấm.
    let accent = settle { x, _ in x < 13 ? (240, 140, 40) : (255, 255, 255) }
    expect("trang trắng có mảng cam: màu \(accent.0.colour)", accent.0.colour <= 3)
    let page = [UInt8](repeating: 255, count: 64 * 36 * 4)
    var flow = ScreenMood(neutral: 5, step: 1, ring: 1, maxStep: 8), seen = Set<Int>(), gentle = true, moves = 0
    flow.drift = true
    for _ in 0..<600 {
        let old = flow.colour
        flow.feed(page, stride: 256, dt: 0.2); _ = flow.tick(dt: 0.2)
        seen.insert(flow.colour); gentle = gentle && abs(flow.colour - old) <= 1; moves += flow.colour == old ? 0 : 1
    }
    expect("tự chuyển màu trên trang trắng: nấc \(seen.sorted()), \(moves) lần trong 120 giây", seen == Set(1...5) && gentle && moves <= 18)
    var capped = white.0; capped.maxStep = 4
    for _ in 0..<10 { _ = capped.tick(dt: 0.2) }
    var pulse = Pulse(); pulse.hit(.kick(1))
    expect("giới hạn sáng 4 khi đang chạy: màn hình \(capped.step), nhạc \(pulse.step(bass: 1, cap: 4))", capped.step == 4 && pulse.step(bass: 1, cap: 4) == 4)
    let all = [black, white, warm, cool, bottom, top]
    expect("đổi từng nấc, hình đứng yên thì đèn đứng yên", all.allSatisfy { $0.smooth && $0.late == 0 })
    return ok
}
