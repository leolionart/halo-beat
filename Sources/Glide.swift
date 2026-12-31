import Foundation

/// Nơi duy nhất được đổi độ sáng và màu: mỗi lần một nấc, hoặc sáng hoặc màu, cách nhau ít nhất `pause` giây.
/// `quick` dành cho độ sáng ở chế độ nhạc: khi sáng đang đổi, màu chỉ chen vào nhiều nhất một lần mỗi `pause` giây.
struct Glide {
    static let pause = 1.2, quick = 0.4
    private(set) var step: Int, colour: Int
    private var wait = 0.0, toneWait = 0.0, colourLast = false

    init(step: Int, colour: Int) { self.step = min(10, max(1, step)); self.colour = min(7, max(1, colour)) }
    var value: Int { colour << 8 | step }

    /// Trả về true khi cần gửi lệnh.
    mutating func move(dt: Double, light: Double, tone: Double, pause: Double = Self.pause) -> Bool {
        wait += dt; toneWait += dt
        guard wait >= pause - 0.001 else { return false }
        let s = Self.toward(step, light, 1...10), c = pause < Self.pause && toneWait < Self.pause && s != step ? colour : Self.toward(colour, tone, 1...7)
        guard s != step || c != colour else { return false }
        // Cần đổi cả hai thì luân phiên.
        if c != colour, s == step || !colourLast { colour = c; colourLast = true; toneWait = 0 } else { step = s; colourLast = false }
        wait = 0
        return true
    }
    private static func toward(_ now: Int, _ goal: Double, _ range: ClosedRange<Int>) -> Int {
        let diff = min(Double(range.upperBound), max(Double(range.lowerBound), goal)) - Double(now)
        return abs(diff) < 0.65 ? now : now + (diff > 0 ? 1 : -1)
    }
}
