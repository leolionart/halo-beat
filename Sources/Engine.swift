import CoreAudio
import CoreGraphics
import Foundation

struct Failure: Error, CustomStringConvertible { let description: String; init(_ s: String) { description = s } }
enum Mode: String { case screen, beat }

/// Đặt bởi SIGINT/SIGTERM khi chạy bằng lệnh.
var stopping: sig_atomic_t = 0

/// Giữ đèn trong lúc chạy và trả về như cũ khi dừng. Dùng chung cho menu bar và dòng lệnh.
final class Engine {
    private let guardian = NSLock()
    private var _mode: Mode, _cap: Int, _drift = true, stopped = false, hurried = false
    var mode: Mode { get { guardian.withLock { _mode } } set { guardian.withLock { _mode = newValue } } }
    /// Nấc sáng cao nhất, 2...10. Đổi được khi đang chạy.
    var cap: Int { get { guardian.withLock { _cap } } set { guardian.withLock { _cap = min(10, max(2, newValue)) } } }
    /// Tự chuyển màu vàng - trắng. Đổi được khi đang chạy.
    var drift: Bool { get { guardian.withLock { _drift } } set { guardian.withLock { _drift = newValue } } }
    var limit = Double.infinity, log = false
    var say: (String) -> Void = { print($0) }
    /// Chế độ nhạc: true khi 5 giây đầu không nghe thấy gì, false khi đã nghe thấy.
    var onSilence: (Bool) -> Void = { _ in }

    private var halo: Halo!, original: HaloState!, glide = Glide(step: 1, colour: 5), ring = 1, lit = false, begin: Date?

    init(mode: Mode, cap: Int) { _mode = mode; _cap = min(10, max(2, cap)) }
    /// `fast` khi màn sắp ngủ: trả đèn ngay, không dịu dần.
    func stop(fast: Bool = false) { guardian.withLock { stopped = true; if fast { hurried = true } } }

    private var done: Bool {
        guardian.withLock { stopped } || stopping != 0 || begin.map { Date().timeIntervalSince($0) > limit } ?? false
    }

    private static let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/halo-beat")
    private static var saved: URL { dir.appendingPathComponent("original.json") }
    private static var leftover: HaloState? { (try? Data(contentsOf: saved)).flatMap { try? JSONDecoder().decode(HaloState.self, from: $0) } }

    private static func locked<T>(_ body: (Halo) throws -> T) throws -> T {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fd = open(dir.appendingPathComponent("lock").path, O_CREAT | O_RDWR, 0o600)
        defer { if fd >= 0 { close(fd) } }
        guard fd >= 0, flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw Failure("Một HaloBeat khác đang điều khiển đèn.") }
        guard let halo = Halo.find() else { throw Failure("Không tìm thấy màn BenQ có đèn MoonHalo.") }
        return try body(halo)
    }

    static func restoreLeftover() throws -> String {
        try locked { halo in
            guard let s = leftover else { return "Không có gì cần trả lại." }
            guard halo.restore(s) else { throw Failure("Chưa trả được đèn về như cũ.") }
            try? FileManager.default.removeItem(at: saved)
            return "Đã trả đèn về như cũ."
        }
    }

    /// Chạy tới khi dừng; gọi từ luồng nền.
    func run() throws {
        try checkPermission()
        try Self.locked { halo in
            // File còn sót nghĩa là lần trước bị ngắt ngang: trạng thái gốc nằm trong file, không phải trên đèn.
            let now = halo.state()
            guard let original = Self.leftover ?? now, let now = now ?? Self.leftover else { throw Failure("Không đọc được trạng thái đèn, dừng để khỏi mất cài đặt cũ.") }
            try JSONEncoder().encode(original).write(to: Self.saved, options: .atomic)
            self.halo = halo; self.original = original
            // Đi tiếp từ mức màn đang nhớ. Đèn tắt thì không đặt mức khác trước được, bật lên là ở đúng mức đó.
            glide = Glide(step: now.light & 0xFF, colour: now.light >> 8)
            ring = now.power >> 8 == 2 ? 2 : 1; lit = now.power & 0xFF == 0x20
            let result = Result { while !done { try mode == .beat ? runBeat() : runScreen() } }
            fadeOut()
            guard halo.restore(original) else { throw Failure("Chưa trả được đèn về như cũ. Bật lại rồi tắt để thử lần nữa.") }
            try? FileManager.default.removeItem(at: Self.saved)
            say("Đã trả đèn về như cũ (\(halo.writes) lệnh, \(halo.failures) lỗi).")
            try result.get()
        }
    }

    /// Bật đèn ở nấc hiện tại của `glide`; không làm gì nếu đèn đang sáng.
    private func lightUp() {
        if !lit { halo.write(0xD7, ring << 8 | 0x20); usleep(100_000); lit = true }
        if begin == nil { begin = Date() }
    }
    private func apply(_ light: Double, _ tone: Double, dt: Double, pause: Double = Glide.pause) {
        guard glide.move(dt: dt, light: light, tone: tone, pause: pause) else { return }
        halo.write(0xD9, glide.value)
        if log { say("sáng \(glide.step), màu \(glide.colour), vòng \(ring == 2 ? 360 : 270)°") }
    }
    /// Dịu dần về nấc 1 rồi mới tắt; nếu đèn vốn đang bật thì về dần mức cũ.
    private func fadeOut() {
        guard lit else { return }
        let light = original.off ? 1 : original.light & 0xFF, tone = min(7, max(1, original.light >> 8))
        func glideTo(_ light: Int, _ tone: Int) {
            while glide.step != light || glide.colour != tone, !guardian.withLock({ hurried }) {
                usleep(100_000)
                apply(Double(light), Double(tone), dt: 0.1, pause: 0.6)
            }
        }
        if !original.off, ring != original.power >> 8 {
            glideTo(1, glide.colour)
            ring = original.power >> 8; halo.write(0xD7, ring << 8 | 0x20); usleep(60_000)
        }
        glideTo(light, tone)
    }

    private func checkPermission() throws {
        if mode == .screen, !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
            throw Failure("Cần quyền ghi màn hình cho HaloBeat.")
        }
    }

    private func runBeat() throws {
        let mutex = NSLock(), audio = SystemAudio()
        var power = 0.0, count = 0, heard = false
        defer { audio.stop() }
        try audio.start { list in
            let bufs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
            guard let b = bufs.first, let p = b.mData?.assumingMemoryBound(to: Float.self) else { return }
            let n = Int(b.mDataByteSize) / 4
            var sum = 0.0
            for i in 0..<n { sum += Double(p[i]) * Double(p[i]) }
            mutex.lock(); defer { mutex.unlock() }
            power += sum; count += n
            if sum > 0 { heard = true }
        }
        say("Đèn đang theo âm lượng.")
        lightUp()
        var mood = MusicMood(own: original.light >> 8, tone: glide.colour), last = 0.0, warned = false
        let start = Date()
        while !done, mode == .beat {
            usleep(100_000)
            let t = Date().timeIntervalSince(start)
            mutex.lock()
            let rms = count > 0 ? (power / Double(count)).squareRoot() : 0, any = heard
            power = 0; count = 0
            mutex.unlock()
            let g = mood.goal(dt: t - last, rms: rms, cap: cap, drift: drift)
            apply(g.light, g.tone, dt: t - last, pause: Glide.quick)
            last = t
            if any == warned, any || t > 5 {
                warned = !any; onSilence(warned)
                if warned { say("Chưa nghe thấy gì: chưa phát nhạc, hoặc chưa cho phép ghi âm thanh hệ thống.") }
            }
        }
    }

    private func runScreen() throws {
        try checkPermission()
        let mutex = NSLock(), feed = ScreenFeed(), row = ScreenMood.width * 4
        var mood = ScreenMood(neutral: original.light >> 8, ring: ring, maxStep: cap)
        var frame = [UInt8](repeating: 0, count: row * ScreenMood.height), frames = 0
        feed.onFrame = { p, stride in
            mutex.lock(); defer { mutex.unlock() }
            for y in 0..<ScreenMood.height { for x in 0..<row { frame[y * row + x] = p[y * stride + x] } }
            frames += 1
        }
        defer { feed.stop() }
        if let e = feed.start() { throw Failure(e) }
        say("Đèn đang theo hình trên màn.")
        lightUp()
        let dt = 0.2
        while !done, mode == .screen {
            usleep(UInt32(dt * 1_000_000))
            if let f = feed.failure { throw Failure("Mất hình màn hình: \(f)") }
            mutex.lock(); let copy = frame, any = frames > 0; mutex.unlock()
            guard any else { continue }
            mood.maxStep = cap; mood.drift = drift
            mood.feed(copy, stride: row, dt: dt)
            let g = mood.goal(dt: dt, step: glide.step)
            if g.turn { ring = mood.ring; halo.write(0xD7, ring << 8 | 0x20); usleep(60_000) }
            apply(g.light, g.tone, dt: dt)
        }
    }
}
