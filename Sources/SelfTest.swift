import Foundation

func selfTest() -> Bool {
    typealias Run = (mood: ScreenMood, lamp: Glide, late: Int, smooth: Bool)
    func settle(_ paint: (Int, Int) -> (r: Int, g: Int, b: Int)) -> Run {
        var px = [UInt8](repeating: 255, count: 64 * 36 * 4)
        for y in 0..<36 { for x in 0..<64 {
            let c = paint(x, y), i = (y * 64 + x) * 4
            px[i] = UInt8(c.b); px[i + 1] = UInt8(c.g); px[i + 2] = UInt8(c.r)
        } }
        var r: Run = (ScreenMood(neutral: 5, ring: 1, maxStep: 8), Glide(step: 1, colour: 5), 0, true)
        for i in 0..<600 {
            let old = r.lamp, ring = r.mood.ring
            r.mood.feed(px, stride: 256, dt: 0.2)
            let g = r.mood.goal(dt: 0.2, step: r.lamp.step)
            if r.mood.ring != ring { r.smooth = r.smooth && old.step == 1 }
            if r.lamp.move(dt: 0.2, light: g.light, tone: g.tone), i > 500 { r.late += 1 }
            r.smooth = r.smooth && abs(r.lamp.step - old.step) + abs(r.lamp.colour - old.colour) <= 1
        }
        return r
    }
    let black = settle { _, _ in (0, 0, 0) }, white = settle { _, _ in (255, 255, 255) }
    let warm = settle { _, _ in (230, 150, 70) }, cool = settle { _, _ in (70, 150, 230) }
    let bottom = settle { _, y in y >= 27 ? (240, 240, 240) : (30, 30, 30) }
    let top = settle { _, y in y < 9 ? (240, 240, 240) : (30, 30, 30) }
    // Trang trắng, có một góc màu cam: màu vẫn phải kéo đèn về phía ấm.
    let accent = settle { x, _ in x < 13 ? (240, 140, 40) : (255, 255, 255) }
    var ok = true
    func expect(_ name: String, _ v: Bool) { print("\(v ? "ĐẠT" : "HỎNG") \(name)"); ok = ok && v }
    expect("màn đen: sáng \(black.lamp.step), màn trắng: sáng \(white.lamp.step)", black.lamp.step == 1 && white.lamp.step == 8)
    expect("hình ấm: màu \(warm.lamp.colour), trắng: \(white.lamp.colour), hình lạnh: \(cool.lamp.colour)", warm.lamp.colour < 5 && white.lamp.colour == 5 && cool.lamp.colour > 5)
    expect("trang trắng có mảng cam: màu \(accent.lamp.colour)", accent.lamp.colour <= 3)
    expect("dưới sáng: vòng 360° và sáng lại nấc \(bottom.lamp.step), trên sáng: vòng 270°", bottom.mood.ring == 2 && bottom.lamp.step > 1 && top.mood.ring == 1)
    let all = [black, white, warm, cool, bottom, top, accent]
    expect("đổi từng nấc, đổi vòng ở nấc 1, hình đứng yên thì đèn đứng yên", all.allSatisfy { $0.smooth && $0.late == 0 })

    let page = [UInt8](repeating: 255, count: 64 * 36 * 4)
    var flow = ScreenMood(neutral: 5, ring: 1, maxStep: 8), lamp = Glide(step: 1, colour: 5), seen = Set<Int>()
    flow.drift = true
    for _ in 0..<600 {
        flow.feed(page, stride: 256, dt: 0.2)
        let g = flow.goal(dt: 0.2, step: lamp.step)
        _ = lamp.move(dt: 0.2, light: g.light, tone: g.tone); seen.insert(lamp.colour)
    }
    expect("tự chuyển màu trên trang trắng: nấc \(seen.sorted())", seen == Set(1...5))

    // Nhạc to 60 giây, nhỏ 60 giây, to lại, rồi im. Thử cả khi âm lượng chung rất nhỏ.
    for gain in [0.3, 0.01] {
        var m = MusicMood(own: 5, tone: 5), lamp = Glide(step: 1, colour: 5), last = -9.0, soft = true, first = 0.0, full = 0.0, marks: [Int] = []
        for i in 1...2400 {
            let t = Double(i) / 10, part = Int((t - 0.05) / 60)
            // Nhịp trống 120 BPM: tiếng giật liên tục nhưng đèn phải đứng yên.
            let kick = i % 5 == 0 ? 1.6 : 0.9
            let g = m.goal(dt: 0.1, rms: gain * [1, 0.25, 1, 0][part] * kick, cap: 8, drift: false), old = lamp
            if lamp.move(dt: 0.1, light: g.light, tone: g.tone, pause: Glide.quick) {
                if t > 120, first == 0 { first = t - 120 }
                if t > 120, full == 0, lamp.step >= 7 { full = t - 120 }
                soft = soft && abs(lamp.step - old.step) + abs(lamp.colour - old.colour) == 1 && t - last >= Glide.quick - 0.01
                last = t
                if t.truncatingRemainder(dividingBy: 60) > 40 { soft = false }
            }
            if i % 600 == 0 { marks.append(lamp.step) }
        }
        expect("âm lượng \(gain): to, nhỏ, to, im thì sáng \(marks), không giật theo trống; tiếng to lên thì đổi sau \(String(format: "%.1f", first)) giây, sáng hẳn sau \(String(format: "%.1f", full)) giây",
               soft && first <= 1 && full <= 5 && marks[0] >= 7 && marks[1] <= 4 && marks[2] >= 7 && marks[3] == 1 && lamp.colour == 5)
    }
    var wander = MusicMood(own: 5, tone: 5), tint = Glide(step: 4, colour: 5), tints = Set<Int>(), shifts = 0
    for _ in 0..<12000 {
        let g = wander.goal(dt: 0.1, rms: 0.1, cap: 4, drift: true)
        if tint.move(dt: 0.1, light: 4, tone: g.tone) { shifts += 1; tints.insert(tint.colour) }
    }
    expect("màu ngẫu nhiên: nấc \(tints.sorted()), \(shifts) lần đổi/20 phút", tints.count >= 6 && shifts > 60 && shifts < 300)
    return ok
}
