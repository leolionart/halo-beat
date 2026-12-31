import Foundation

/// Âm lượng to nhỏ thành độ sáng, màu thì trôi ngẫu nhiên theo thời gian. Không nghe nhịp.
struct MusicMood {
    let own: Int
    private(set) var loud = 0.0 // 0...1
    private var db = -60.0, trend: Double?, high = -40.0, low = -48.0
    private var tone: Double, target: Double, rest = 0.0

    /// `own` là màu dùng khi tắt tự chuyển màu, `tone` là màu đèn đang có.
    init(own: Int, tone: Int) { self.own = own; self.tone = Double(tone); target = Double(tone) }

    /// Đích cho `Glide`. `rms` là độ lớn trung bình của tiếng trong `dt` giây vừa qua, 1 là to nhất.
    mutating func goal(dt: Double, rms: Double, cap: Int, drift: Bool) -> (light: Double, tone: Double) {
        let now = max(-60, 20 * log10(max(rms, 1e-6))), k = 1 - exp(-dt / 3)
        db += (now - db) * (1 - exp(-dt / 0.8)) // đủ nhanh để theo kịp, đủ chậm để không giật theo trống
        // So với khoảng to nhỏ của mấy phút gần đây, vì nhạc thường chỉ chênh nhau vài dB. Lúc im thì không tính.
        if rms > 1e-4 {
            let v = trend.map { $0 + (now - $0) * k } ?? now
            if trend == nil { high = max(v, -40); low = high }
            trend = v
            high = max(v, high - 0.05 * dt, -40)
            low = max(min(v, low + 0.05 * dt), high - 30)
        }
        let span = max(8, high - low)
        loud = min(1, max(0, (db - high + span) / span))

        // Trôi 1 nấc mỗi 4 giây tới một màu bất kỳ, nghỉ 5-20 giây rồi chọn màu khác.
        if !drift { tone = Double(own); target = tone } else if tone != target {
            tone += min(dt / 4, max(-dt / 4, target - tone))
            if tone == target { rest = .random(in: 5...20) }
        } else {
            rest -= dt
            if rest <= 0 { target = Double((1...7).filter { abs(Double($0) - tone) >= 2 }.randomElement()!) }
        }
        return (1 + loud * Double(cap - 1), tone)
    }
}
