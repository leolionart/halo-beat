# halo-beat

Điều khiển đèn MoonHalo của màn BenQ RD320U. Bản thử, chưa có giao diện. Có hai chế độ:

- **Theo màn hình** (mặc định): viền màn sáng thì đèn sáng, hình ấm hay lạnh thì đèn ấm hay lạnh theo, phần dưới sáng hơn hẳn thì bật vòng 360°. Đổi chậm từng nấc.
- **Theo nhạc** (`beat`): nháy theo bass và nhịp trống Mac đang phát.

## Dùng

```bash
./halo                # theo màn hình; Ctrl+C để dừng, đèn tự về như cũ
./halo --max 5        # giới hạn độ sáng ở nấc 5 (mặc định 8, tối đa 10)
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
