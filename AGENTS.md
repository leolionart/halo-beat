# halo-beat

App menu bar và CLI Swift điều khiển đèn MoonHalo theo màn hình hoặc theo nhạc. Cách dùng: `README.md`.

- `Sources/Halo.swift`: DDC/CI qua IOAVService (API riêng của Apple).
- `Sources/SystemAudio.swift`: Core Audio process tap.
- `Sources/MusicMood.swift`: âm lượng thành độ sáng, màu ngẫu nhiên.
- `Sources/ScreenMood.swift`: lấy hình thu nhỏ (ScreenCaptureKit) và đổi thành sáng, màu, vòng.
- `Sources/Glide.swift`: đổi sáng và màu từng nấc.
- `Sources/SelfTest.swift`: âm lượng, hình mẫu và kiểm tra.
- `Sources/Engine.swift`: vòng lặp chính, giữ và trả trạng thái đèn; menu bar và CLI dùng chung.
- `Sources/MenuBar.swift`: giao diện. `Sources/main.swift`: không có tham số thì mở menu bar, có thì chạy lệnh.
- `scripts/make-icon.swift`: vẽ lại `Resources/AppIcon.icns`.

## Phải biết

- `D7`: byte cao là vòng sáng (01 = 270°, 02 = 360°), byte thấp 10 tắt / 20 bật / 30 tự động. `D9`: byte cao nhiệt màu 1-7, byte thấp độ sáng 1-10. Đọc D7 và D9 trả max `0231` và `070A`; code dựa vào đó để không ghi nhầm màn khác.
- Không có lệnh DDC nào chỉnh từng đoạn đèn: Display Pilot 2 cũng chỉ có bật/tắt, sáng, màu, 270°/360°.
- Trạng thái gốc lưu ở `~/Library/Application Support/halo-beat/original.json` tới khi trả đèn xong. File còn sót thì ưu tiên file, không đọc lại từ đèn.
- App phải mở qua `open` (script `halo` đã làm) để quyền âm thanh và màn hình thuộc về HaloBeat. Thiếu quyền âm thanh thì chỉ nhận toàn số 0, không báo lỗi.
- Trong `MenuBar.swift`, báo xong từ luồng nền phải qua `onMain`, không dùng `DispatchQueue.main`: hàng đợi đó có thể bị lệnh thoát chiếm và app treo.
- Ký bằng chứng chỉ "HomeMonitor Development" trong keychain để quyền giữ qua các lần build. Đừng ký ad-hoc: mỗi lần build macOS sẽ coi là app khác và từ chối quyền đã cấp.
- Đèn không được nhảy: mọi thay đổi sáng và màu, kể cả bật, tắt, đổi chế độ, đều qua `Glide` (`Sources/Glide.swift`), mỗi lần một nấc. Đổi vòng chỉ làm ở nấc 1. Chế độ nhạc không bắt nhịp, chỉ theo âm lượng: chớp theo trống đã thử, gây nhức đầu.
- Đèn đang tắt thì màn bỏ qua lệnh `D9`. Vì vậy khi tắt, đèn dịu về nấc 1 và ở lại nấc đó, để lần bật sau lên từ nấc 1.
- Thiết bị gộp chỉ chứa tap, không thêm EVO4 vào vì sẽ lẫn kênh micro.

## Kiểm tra

`./build.sh && ./halo selftest`, rồi chạy `./halo --log --seconds 15` và `./halo beat --seconds 15` khi đang phát nhạc.
