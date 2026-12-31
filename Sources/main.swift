import CoreAudio
import CoreGraphics
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func option(_ name: String) -> Double? { args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? Double(args[$0 + 1]) : nil } }
struct Failure: Error, CustomStringConvertible { let description: String; init(_ s: String) { description = s } }
func die(_ s: String) -> Never { print(s); exit(1) }

if args.contains("selftest") { exit(selfTest() ? 0 : 1) }
if let i = args.firstIndex(of: "synth"), i + 1 < args.count {
    try writeWav(synth(bpm: 120, seconds: 15, rate: 48000, gain: 0.9), rate: 48000, to: args[i + 1]); exit(0)
}

let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/halo-beat")
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
let lock = open(dir.appendingPathComponent("lock").path, O_CREAT | O_RDWR, 0o600)
guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else { die("halo-beat đang chạy rồi.") }
let saved = dir.appendingPathComponent("original.json")

guard let halo = Halo.find() else { die("Không tìm thấy màn BenQ có đèn MoonHalo.") }
// File còn sót nghĩa là lần trước bị ngắt ngang: trạng thái gốc nằm trong file, không phải trên đèn.
let leftover = (try? Data(contentsOf: saved)).flatMap { try? JSONDecoder().decode(HaloState.self, from: $0) }
if args.contains("restore") {
    guard let s = leftover else { print("Không có gì cần trả lại."); exit(0) }
    guard halo.restore(s) else { die("Chưa trả được đèn về như cũ.") }
    try? FileManager.default.removeItem(at: saved); print("Đã trả đèn về như cũ."); exit(0)
}
let beatMode = args.contains("beat")
if !beatMode, !CGPreflightScreenCaptureAccess() {
    CGRequestScreenCaptureAccess()
    die("Cần quyền ghi màn hình: bật HaloBeat trong System Settings > Privacy & Security > Screen & System Audio Recording, rồi chạy lại.")
}
guard let original = leftover ?? halo.state() else { die("Không đọc được trạng thái đèn, dừng để khỏi mất cài đặt cũ.") }
try JSONEncoder().encode(original).write(to: saved, options: .atomic)

var stopping: sig_atomic_t = 0
for s in [SIGINT, SIGTERM, SIGHUP] { signal(s) { _ in stopping = 1 } }

let mutex = NSLock()
var detector: BeatDetector?
var pending: [Beat] = [], bass = 0.0, kicks = 0, snares = 0, heard = false
let audio = SystemAudio()
var exitCode: Int32 = 0
var begin = Date()
let limit = option("--seconds") ?? .infinity

func runBeat() throws {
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
    mutex.lock(); detector = BeatDetector(rate: audio.rate); mutex.unlock()
    print("Đang nghe âm thanh hệ thống (\(Int(audio.rate)) Hz).")

    halo.write(0xD7, original.power & 0xFF00 | 0x20)
    usleep(100_000)
    let gap = 1 / min(16, max(1, option("--rate") ?? 15)), colour = original.light & 0xFF00
    begin = Date()
    var pulse = Pulse(), step = 0, lastWrite = 0.0, last = 0.0, warned = false
    while stopping == 0 {
        let t = Date().timeIntervalSince(begin)
        if t > limit { break }
        mutex.lock()
        let beats = pending, level = bass, any = heard
        pending.removeAll(keepingCapacity: true)
        mutex.unlock()
        pulse.decay(t - last); last = t
        beats.forEach { pulse.hit($0) }
        let next = pulse.step(bass: level)
        if next != step, t - lastWrite >= gap { halo.write(0xD9, colour | next); step = next; lastWrite = t }
        if !any, !warned, t > 5 { print("Chưa nghe thấy gì: chưa phát nhạc, hoặc chưa cho phép ghi âm thanh hệ thống."); warned = true }
        usleep(4000)
    }
    print("Kết thúc sau \(Int(last)) giây: \(kicks) nhịp bass, \(snares) nhịp trống khác, \(halo.writes) lệnh, \(halo.failures) lỗi.")
}

func runScreen() throws {
    let base = original.light >> 8, cap = min(10, max(2, Int(option("--max") ?? 8)))
    var mood = ScreenMood(neutral: base, step: 1, ring: 1, maxStep: cap)
    let size = ScreenMood.width * 4 * ScreenMood.height
    var frame = [UInt8](repeating: 0, count: size), frames = 0
    let feed = ScreenFeed()
    feed.onFrame = { p, stride in
        mutex.lock(); defer { mutex.unlock() }
        for y in 0..<ScreenMood.height { for x in 0..<ScreenMood.width * 4 { frame[y * ScreenMood.width * 4 + x] = p[y * stride + x] } }
        frames += 1
    }
    defer { feed.stop() }
    if let e = feed.start() { throw Failure(e) }
    print("Đèn đang theo hình trên màn.")
    halo.write(0xD9, mood.colour << 8 | mood.step)
    usleep(60_000)
    halo.write(0xD7, mood.ring << 8 | 0x20)
    begin = Date()
    let dt = 0.2
    while stopping == 0, Date().timeIntervalSince(begin) <= limit {
        usleep(UInt32(dt * 1_000_000))
        if let f = feed.failure { throw Failure("Mất hình màn hình: \(f)") }
        mutex.lock(); let copy = frame, any = frames > 0; mutex.unlock()
        guard any else { continue }
        mood.feed(copy, stride: ScreenMood.width * 4, dt: dt)
        guard let c = mood.tick(dt: dt) else { continue }
        if c.light { halo.write(0xD9, mood.colour << 8 | mood.step); usleep(60_000) }
        if c.ring { halo.write(0xD7, mood.ring << 8 | 0x20) }
        if args.contains("--log") { print("sáng \(mood.step), màu \(mood.colour), vòng \(mood.ring == 2 ? 360 : 270)°") }
    }
    print("Kết thúc: \(frames) hình, \(halo.writes) lệnh, \(halo.failures) lỗi.")
}

do { if beatMode { try runBeat() } else { try runScreen() } } catch { print("Dừng: \(error)"); exitCode = 1 }
audio.stop()
if halo.restore(original) { try? FileManager.default.removeItem(at: saved); print("Đã trả đèn về như cũ.") }
else { print("Chưa trả được đèn về như cũ, chạy ./halo restore."); exitCode = 1 }
exit(exitCode)
