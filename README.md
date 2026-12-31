# halo-beat

Điều khiển đèn MoonHalo của màn BenQ RD320U. App nằm trên thanh menu bar, kèm lệnh `./halo` cho Terminal. Có hai chế độ:

- **Theo màn hình** (mặc định): viền màn sáng thì đèn sáng, hình ấm hay lạnh thì đèn ấm hay lạnh theo, phần dưới sáng hơn hẳn thì bật vòng 360°. Màn toàn trắng, xám thì màu đèn trôi chậm giữa vàng và trắng. Đổi chậm từng nấc.
- **Theo nhạc** (`beat`): nháy theo bass và nhịp trống Mac đang phát, màu đi dần qua lại từ vàng tới trắng lạnh.

## Build

Cần Mac Apple Silicon, macOS 14.2 trở lên và Xcode Command Line Tools. Mới thử trên BenQ RD320U.

`build.sh` ký app bằng chứng chỉ có tên trong biến `HALO_SIGN_ID`, mặc định là `HomeMonitor Development` (chứng chỉ trên máy tác giả). Trên máy khác, xem các chứng chỉ đang có:

```bash
security find-identity -v -p codesigning
```

rồi build với tên chứng chỉ của bạn:

```bash
HALO_SIGN_ID="Tên chứng chỉ" ./build.sh
```

Không có chứng chỉ thì dùng `HALO_SIGN_ID=- ./build.sh`. Cách này vẫn chạy, nhưng mỗi lần build lại phải xóa HaloBeat khỏi danh sách quyền của macOS rồi cấp lại.

## Dùng trên menu bar

Sau khi build, mở `build/HaloBeat.app`. App không có ở Dock, chỉ có biểu tượng màn hình trên menu bar: có vòng sáng bao quanh là đang bật.

- **Bật đèn / Tắt đèn**: tắt thì đèn về như trước khi bật.
- **Theo màn hình / Theo nhạc**: đổi được khi đèn đang chạy.
- **Tự chuyển màu vàng – trắng**: bỏ chọn thì đèn giữ màu sẵn có, chỉ đổi khi hình trên màn có màu.
- **Độ sáng tối đa**: từ nấc 2 tới 10, áp dụng cho cả hai chế độ.

App nhớ lựa chọn cho lần mở sau, tự trả đèn khi màn ngủ và chạy lại khi màn thức.

## Dùng bằng lệnh

```bash
./halo                # theo màn hình; Ctrl+C để dừng, đèn tự về như cũ
./halo --max 5        # giới hạn độ sáng ở nấc 5 (mặc định 8, chế độ nhạc 10)
./halo --no-drift     # không tự chuyển màu vàng – trắng, dùng được cho cả hai chế độ
./halo --log          # in ra mỗi lần đèn đổi
./halo beat           # theo nhạc
./halo beat --rate 8  # tối đa 8 lệnh/giây (mặc định 15, tối đa 16)
./halo --seconds 60   # tự dừng sau 60 giây, dùng được cho cả hai chế độ
./halo restore        # trả đèn về như cũ nếu lần trước bị ngắt ngang
./halo selftest       # kiểm tra bằng nhạc và hình mẫu, không đụng tới đèn
./build.sh            # build lại sau khi sửa code
```

Quyền cần bật cho HaloBeat tại System Settings > Privacy & Security > Screen & System Audio Recording: ghi màn hình cho chế độ theo màn hình, ghi âm thanh hệ thống cho chế độ theo nhạc. App chỉ phân tích trực tiếp, không lưu hình hay âm thanh, không dùng micro.

## Giới hạn

- Đèn có 10 nấc sáng, 7 nấc nhiệt màu, không có RGB. Cả vòng dùng chung một độ sáng, không làm sáng riêng từng góc được; chỉ chọn được vòng 270° hoặc 360°.
- Chế độ nhạc nghe mọi âm thanh của máy, kể cả thông báo và cuộc gọi.
- Chưa rõ màn có lưu mỗi lần đổi sáng vào bộ nhớ trong hay không; tránh để chạy cả ngày.
- Chế độ nhạc chớp nhanh, tránh dùng gần người nhạy cảm với ánh sáng nhấp nháy.

## Giấy phép

[MIT](LICENSE)
