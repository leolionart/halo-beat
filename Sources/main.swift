import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
// Mở từ Finder thì không có tham số: chạy app menu bar.
if args.count == 1 { runMenuBarApp() }

func option(_ name: String) -> Double? { args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? Double(args[$0 + 1]) : nil } }

do {
    switch args[1] {
    case "selftest": exit(selfTest() ? 0 : 1)
    case "synth" where args.count > 2: try writeWav(synth(bpm: 120, seconds: 15, rate: 48000, gain: 0.9), rate: 48000, to: args[2])
    case "restore": print(try Engine.restoreLeftover())
    case "screen", "beat":
        for s in [SIGINT, SIGTERM, SIGHUP] { signal(s) { _ in stopping = 1 } }
        let mode = Mode(rawValue: args[1])!
        let engine = Engine(mode: mode, cap: Int(option("--max") ?? (mode == .beat ? 10 : 8)))
        engine.rate = option("--rate") ?? 15
        engine.limit = option("--seconds") ?? .infinity
        engine.drift = !args.contains("--no-drift")
        engine.log = args.contains("--log")
        try engine.run()
    default: print("Lệnh lạ: \(args[1]). Xem README.md."); exit(2)
    }
} catch {
    print("Dừng: \(error)"); exit(1)
}
