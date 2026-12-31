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
    private var _mode: Mode, _cap: Int, _drift = true, stopped = false
    var mode: Mode { get { guardian.withLock { _mode } } set { guardian.withLock { _mode = newValue } } }
    /// Nấc sáng cao nhất, 2...10. Đổi được khi đang chạy.
    var cap: Int { get { guardian.withLock { _cap } } set { guardian.withLock { _cap = min(10, max(2, newValue)) } } }
    /// Tự chuyển màu vàng - trắng. Đổi được khi đang chạy.
    var drift: Bool { get { guardian.withLock { _drift } } set { guardian.withLock { _drift = newValue } } }
    var rate = 15.0, limit = Double.infinity, log = false
    var say: (String) -> Void = { print($0) }
    /// Chế độ nhạc: true khi 5 giây đầu không nghe thấy gì, false khi đã nghe thấy.
    var onSilence: (Bool) -> Void = { _ in }

    private var halo: Halo!, original: HaloState!, step = 1, begin: Date?

    init(mode: Mode, cap: Int) { _mode = mode; _cap = min(10, max(2, cap)) }
    func stop() { guardian.withLock { stopped = true } }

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
            guard let original = Self.leftover ?? halo.state() else { throw Failure("Không đọc được trạng thái đèn, dừng để khỏi mất cài đặt cũ.") }
            try JSONEncoder().encode(original).write(to: Self.saved, options: .atomic)
            self.halo = halo; self.original = original
            let result = Result { while !done { try mode == .beat ? runBeat() : runScreen() } }
            guard halo.restore(original) else { throw Failure("Chưa trả được đèn về như cũ. Bật lại rồi tắt để thử lần nữa.") }
            try? FileManager.default.removeItem(at: Self.saved)
            say("Đã trả đèn về như cũ (\(halo.writes) lệnh, \(halo.failures) lỗi).")
            try result.get()
        }
    }

    private func checkPermission() throws {
        if mode == .screen, !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
            throw Failure("Cần quyền ghi màn hình cho HaloBeat.")
        }
    }

    private func runBeat() throws {
        let mutex = NSLock(), audio = SystemAudio()
        var detector: BeatDetector?, pending: [Beat] = [], bass = 0.0, kicks = 0, snares = 0, heard = false
        defer { audio.stop() }
        try audio.start { list in
            let bufs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
            guard let b = bufs.first, let p = b.mData?.assumingMemoryBound(to: Float.self), b.mNumberChannels > 0 else { return }
            let ch = Int(b.mNumberChannels), frames = Int(b.mDataByteSize) / 4 / ch
            mutex.lock(); defer { mutex.unlock() }
            guard let d = detector else { return }
            for f in 0..<frames {
                var x: Float = 0
                for c in 0..<ch { x += p[f * ch + c] }
                if x != 0 { heard = true }
                d.feed(x / Float(ch)) { beat in
                    pending.append(beat)
                    if case .kick = beat { kicks += 1 } else { snares += 1 }
                }
            }
            bass = d.bass
        }
        mutex.withLock { detector = BeatDetector(rate: audio.rate) }
        say("Đèn đang theo nhạc (\(Int(audio.rate)) Hz).")
        halo.write(0xD7, original.power & 0xFF00 | 0x20)
        usleep(100_000)
        let gap = 1 / min(16, max(1, rate)), start = Date()
        if begin == nil { begin = start }
        var pulse = Pulse(), lastWrite = 0.0, last = 0.0, warned = false
        // Màu đi qua lại giữa vàng (1) và trắng lạnh (7), đổi nấc đúng nhịp bass, cách nhau ít nhất 2 giây.
        let own = min(7, max(1, original.light >> 8))
        var colour = own, sent = own, way = -1, turned = 0.0
        step = 0
        while !done, mode == .beat {
            let t = Date().timeIntervalSince(start), top = cap
            mutex.lock()
            let beats = pending, level = bass, any = heard
            pending.removeAll(keepingCapacity: true)
            mutex.unlock()
            pulse.decay(t - last); last = t
            beats.forEach { pulse.hit($0) }
            if !drift { colour = own } else if t - turned >= 2, beats.contains(where: { if case .kick = $0 { return true } else { return false } }) {
                if !(1...7).contains(colour + way) { way = -way }
                colour += way; turned = t
            }
            let next = pulse.step(bass: level, cap: top)
            if next != step || colour != sent, t - lastWrite >= gap {
                halo.write(0xD9, colour << 8 | next); step = next; sent = colour; lastWrite = t
            }
            if any == warned, any || t > 5 {
                warned = !any; onSilence(warned)
                if warned { say("Chưa nghe thấy gì: chưa phát nhạc, hoặc chưa cho phép ghi âm thanh hệ thống.") }
            }
            usleep(4000)
        }
        step = max(1, step)
        say("Chế độ nhạc: \(Int(last)) giây, \(kicks) nhịp bass, \(snares) nhịp trống khác.")
    }

    private func runScreen() throws {
        try checkPermission()
        let mutex = NSLock(), feed = ScreenFeed(), row = ScreenMood.width * 4
        var mood = ScreenMood(neutral: original.light >> 8, step: step, ring: 1, maxStep: cap)
        var frame = [UInt8](repeating: 0, count: row * ScreenMood.height), frames = 0
        feed.onFrame = { p, stride in
            mutex.lock(); defer { mutex.unlock() }
            for y in 0..<ScreenMood.height { for x in 0..<row { frame[y * row + x] = p[y * stride + x] } }
            frames += 1
        }
        defer { feed.stop() }
        if let e = feed.start() { throw Failure(e) }
        say("Đèn đang theo hình trên màn.")
        halo.write(0xD9, mood.colour << 8 | mood.step)
        usleep(60_000)
        halo.write(0xD7, mood.ring << 8 | 0x20)
        if begin == nil { begin = Date() }
        let dt = 0.2
        while !done, mode == .screen {
            usleep(UInt32(dt * 1_000_000))
            if let f = feed.failure { throw Failure("Mất hình màn hình: \(f)") }
            mutex.lock(); let copy = frame, any = frames > 0; mutex.unlock()
            guard any else { continue }
            mood.maxStep = cap; mood.drift = drift
            mood.feed(copy, stride: row, dt: dt)
            guard let c = mood.tick(dt: dt) else { continue }
            if c.light { halo.write(0xD9, mood.colour << 8 | mood.step); usleep(60_000) }
            if c.ring { halo.write(0xD7, mood.ring << 8 | 0x20) }
            step = mood.step
            if log { say("sáng \(mood.step), màu \(mood.colour), vòng \(mood.ring == 2 ? 360 : 270)°") }
        }
    }
}
