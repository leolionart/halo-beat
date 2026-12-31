import CoreGraphics
import CoreMedia
import Foundation
import ScreenCaptureKit

/// Đổi hình trên màn thành độ sáng, nhiệt màu và vòng sáng. Mỗi lần chỉ đổi một nấc để đèn chuyển êm.
struct ScreenMood {
    static let width = 64, height = 36
    let neutral: Int
    var maxStep: Int
    /// Hình trắng, xám hoặc đen thì màu đèn trôi chậm giữa vàng và trắng, một vòng 60 giây.
    var drift = false
    private(set) var step: Int, colour: Int, ring: Int
    private var luma = 0.0, warmth = 0.0, vivid = 0.0, clock = 0.0, tilt = 0.0, started = false, ringAge = 0.0

    init(neutral: Int, step: Int, ring: Int, maxStep: Int) {
        self.neutral = neutral; colour = neutral; self.step = step; self.ring = ring; self.maxStep = maxStep
    }

    /// Ảnh BGRA 64x36. Chỉ tính phần viền, vì đèn nằm quanh mép màn.
    mutating func feed(_ p: UnsafePointer<UInt8>, stride: Int, dt: Double) {
        let w = Self.width, h = Self.height
        var r = 0.0, g = 0.0, b = 0.0, n = 0.0, low = 0.0, lowN = 0.0, rest = 0.0, restN = 0.0, hue = 0.0, sat = 0.0
        for y in 0..<h {
            for x in 0..<w where x < w / 5 || x >= w - w / 5 || y < h / 4 || y >= h - h / 4 {
                let q = p + y * stride + x * 4
                let bb = Double(q[0]), gg = Double(q[1]), rr = Double(q[2])
                let l = (0.2126 * rr + 0.7152 * gg + 0.0722 * bb) / 255
                // Điểm càng đậm màu càng có tiếng nói, để nền trắng không lấn hết màu.
                let top = max(rr, gg, bb), s = (top - min(rr, gg, bb)) / 255
                hue += s * (rr - bb) / max(1, top); sat += s
                r += rr; g += gg; b += bb; n += 1
                if y >= h - h / 4 { low += l; lowN += 1 } else { rest += l; restN += 1 }
            }
        }
        let l = (0.2126 * r + 0.7152 * g + 0.0722 * b) / n / 255
        let c = sat > 0 ? hue / sat : 0, v = min(1, sat / n / 0.15), d = low / lowN - rest / restN
        let k = started ? 1 - exp(-dt / 0.7) : 1, slow = started ? 1 - exp(-dt / 2) : 1
        luma += (l - luma) * k; warmth += (c - warmth) * slow; vivid += (v - vivid) * slow; tilt += (d - tilt) * slow
        started = true
    }

    /// Trả về lệnh cần gửi, nil nếu giữ nguyên.
    mutating func tick(dt: Double) -> (ring: Bool, light: Bool)? {
        ringAge += dt; clock += dt
        var turned = false
        // Nửa dưới sáng hơn hẳn thì bật cả cạnh dưới (360°); giữ ít nhất 5 giây để khỏi chập chờn.
        let want = tilt > 0.15 ? 2 : tilt < 0.05 ? 1 : ring
        if want != ring, ringAge >= 5 { ring = want; ringAge = 0; turned = true }
        let s = Self.toward(step, 1 + luma * Double(maxStep - 1), 1...maxStep)
        let base = drift ? 3 + 2 * cos(2 * .pi * clock / 60) : Double(neutral)
        let c = Self.toward(colour, base * (1 - vivid) + (4 - 4.5 * warmth) * vivid, 1...7)
        let changed = s != step || c != colour
        step = s; colour = c
        return turned || changed ? (turned, changed) : nil
    }
    private static func toward(_ now: Int, _ goal: Double, _ range: ClosedRange<Int>) -> Int {
        let g = min(Double(range.upperBound), max(Double(range.lowerBound), goal)), diff = g - Double(now)
        return abs(diff) < 0.65 ? min(range.upperBound, max(range.lowerBound, now)) : now + (diff > 0 ? 1 : -1)
    }
}

/// Lấy ảnh thu nhỏ của màn BenQ, 5 hình/giây. Không lưu ảnh.
final class ScreenFeed: NSObject, SCStreamOutput, SCStreamDelegate {
    private var stream: SCStream?
    private let queue = DispatchQueue(label: "halo.screen")
    var onFrame: ((UnsafePointer<UInt8>, Int) -> Void)?
    private(set) var failure: String?

    func start() -> String? {
        let done = DispatchSemaphore(value: 0)
        var problem: String? = "Không lấy được hình màn hình (quá thời gian chờ)."
        SCShareableContent.getWithCompletionHandler { content, error in
            guard let all = content?.displays, let d = all.first(where: { CGDisplayVendorNumber($0.displayID) == 0x09D1 }) ?? all.first else {
                problem = "Không lấy được hình màn hình: \(error?.localizedDescription ?? "không thấy màn")"; done.signal(); return
            }
            let c = SCStreamConfiguration()
            c.width = ScreenMood.width; c.height = ScreenMood.height
            c.pixelFormat = kCVPixelFormatType_32BGRA; c.showsCursor = false
            c.minimumFrameInterval = CMTime(value: 1, timescale: 5)
            let s = SCStream(filter: SCContentFilter(display: d, excludingWindows: []), configuration: c, delegate: self)
            do { try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: self.queue) } catch { problem = "\(error)"; done.signal(); return }
            self.stream = s
            s.startCapture { e in problem = e.map { "Không lấy được hình màn hình: \($0.localizedDescription)" }; done.signal() }
        }
        _ = done.wait(timeout: .now() + 10)
        return problem
    }
    func stop() {
        let done = DispatchSemaphore(value: 0)
        stream?.stopCapture { _ in done.signal() }
        if stream != nil { _ = done.wait(timeout: .now() + 2) }
    }
    func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let px = CMSampleBufferGetImageBuffer(b) else { return } // hình không đổi thì không có ảnh mới
        CVPixelBufferLockBaseAddress(px, .readOnly); defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(px), CVPixelBufferGetHeight(px) >= ScreenMood.height else { return }
        onFrame?(UnsafePointer(base.assumingMemoryBound(to: UInt8.self)), CVPixelBufferGetBytesPerRow(px))
    }
    func stream(_ s: SCStream, didStopWithError e: Error) { failure = e.localizedDescription }
}
