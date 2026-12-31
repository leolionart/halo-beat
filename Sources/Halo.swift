import Foundation
import IOKit

// IOAVService là API riêng của Apple, đường DDC/CI duy nhất trên Apple Silicon.
@_silgen_name("IOAVServiceCreateWithService")
private func IOAVServiceCreateWithService(_ a: CFAllocator?, _ s: io_service_t) -> Unmanaged<CFTypeRef>?
@_silgen_name("IOAVServiceReadI2C")
private func IOAVServiceReadI2C(_ s: CFTypeRef, _ chip: UInt32, _ off: UInt32, _ buf: UnsafeMutableRawPointer, _ n: UInt32) -> IOReturn
@_silgen_name("IOAVServiceWriteI2C")
private func IOAVServiceWriteI2C(_ s: CFTypeRef, _ chip: UInt32, _ off: UInt32, _ buf: UnsafeMutableRawPointer, _ n: UInt32) -> IOReturn

struct HaloState: Codable, Equatable {
    var power: Int, light: Int
    var off: Bool { power & 0xFF == 0x10 }
}

/// Đèn MoonHalo. D7: byte cao = vòng sáng, byte thấp = 0x10 tắt / 0x20 bật.
/// D9: byte cao = nhiệt màu 1-7, byte thấp = độ sáng 1-10.
final class Halo {
    private let service: CFTypeRef
    private(set) var writes = 0
    private(set) var failures = 0

    /// Chỉ nhận màn hình có D7 và D9 đúng dạng MoonHalo, để không ghi nhầm màn khác.
    static func find() -> Halo? {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &it) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(it) }
        while case let s = IOIteratorNext(it), s != 0 {
            defer { IOObjectRelease(s) }
            let loc = IORegistryEntryCreateCFProperty(s, "Location" as CFString, nil, 0)?.takeRetainedValue() as? String
            guard loc == "External", let av = IOAVServiceCreateWithService(nil, s)?.takeRetainedValue() else { continue }
            let h = Halo(av)
            if h.read(0xD9)?.max == 0x070A, h.read(0xD7)?.max == 0x0231 { return h }
        }
        return nil
    }

    private init(_ s: CFTypeRef) { service = s }

    func read(_ code: UInt8) -> (max: Int, cur: Int)? {
        for _ in 0..<6 {
            var p: [UInt8] = [0x82, 0x01, code, 0]
            p[3] = p[0..<3].reduce(0x6E ^ 0x51, ^)
            var r = [UInt8](repeating: 0, count: 11)
            let sent = IOAVServiceWriteI2C(service, 0x37, 0x51, &p, 4) == 0
            usleep(50_000)
            let got = sent && IOAVServiceReadI2C(service, 0x37, 0x51, &r, 11) == 0
            usleep(50_000)
            if got, r[0..<10].reduce(0x50, ^) == r[10], r[2] == 2, r[3] == 0, r[4] == code {
                return (Int(r[6]) << 8 | Int(r[7]), Int(r[8]) << 8 | Int(r[9]))
            }
        }
        return nil
    }

    func write(_ code: UInt8, _ v: Int) {
        var p: [UInt8] = [0x84, 0x03, code, UInt8(v >> 8 & 255), UInt8(v & 255), 0]
        p[5] = p[0..<5].reduce(0x6E ^ 0x51, ^)
        writes += 1
        if IOAVServiceWriteI2C(service, 0x37, 0x51, &p, 6) != 0 { failures += 1 }
    }

    func state() -> HaloState? {
        guard let p = read(0xD7), let l = read(0xD9) else { return nil }
        return HaloState(power: p.cur, light: l.cur)
    }

    /// Đèn vốn tắt thì để lại ở nấc 1: màn bỏ qua lệnh sáng khi đèn tắt, còn trả mức cũ trước khi tắt thì đèn lóe lên.
    func restore(_ s: HaloState) -> Bool {
        for _ in 0..<5 {
            usleep(100_000); write(0xD9, s.off ? s.light & 0xFF00 | 1 : s.light)
            usleep(150_000); write(0xD7, s.power)
            usleep(300_000)
            if let now = state(), now.power == s.power, s.off || now.light == s.light { return true }
        }
        return false
    }
}
