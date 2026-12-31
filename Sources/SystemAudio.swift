import CoreAudio
import Foundation

struct AudioError: Error, CustomStringConvertible {
    let what: String, code: OSStatus
    var description: String { "\(what) lỗi \(code)" }
}
private func check(_ s: OSStatus, _ what: String) throws { if s != noErr { throw AudioError(what: what, code: s) } }

/// Nghe mọi âm thanh máy đang phát (Core Audio tap, macOS 14.2+). Không dùng micro, không ghi lại.
final class SystemAudio {
    private var tap = AudioObjectID(kAudioObjectUnknown), device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private(set) var rate = 0.0

    func start(_ onSamples: @escaping (UnsafePointer<AudioBufferList>) -> Void) throws {
        let d = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        d.isPrivate = true; d.muteBehavior = .unmuted; d.name = "halo-beat"
        try check(AudioHardwareCreateProcessTap(d, &tap), "Tạo tap")
        var addr = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var f = AudioStreamBasicDescription(), size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try check(AudioObjectGetPropertyData(tap, &addr, 0, nil, &size, &f), "Đọc định dạng")
        guard f.mFormatFlags & kAudioFormatFlagIsFloat != 0, f.mBitsPerChannel == 32 else { throw AudioError(what: "Định dạng âm thanh lạ", code: -1) }
        rate = f.mSampleRate
        let desc: [String: Any] = [
            kAudioAggregateDeviceNameKey: "halo-beat", kAudioAggregateDeviceUIDKey: "halo-beat-\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: d.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        try check(AudioHardwareCreateAggregateDevice(desc as CFDictionary, &device), "Tạo thiết bị")
        try check(AudioDeviceCreateIOProcIDWithBlock(&proc, device, DispatchQueue(label: "halo.audio", qos: .userInteractive)) { _, input, _, _, _ in onSamples(input) }, "Tạo IOProc")
        try check(AudioDeviceStart(device, proc), "Bắt đầu nghe")
    }

    func stop() {
        if let p = proc { AudioDeviceStop(device, p); AudioDeviceDestroyIOProcID(device, p); proc = nil }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device); device = 0 }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap); tap = 0 }
    }
}
