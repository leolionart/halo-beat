# Changelog

## 0.5 (2027-01-01)

- Chế độ nhạc phản ứng nhanh hơn: độ sáng bắt đầu đổi trong khoảng 1 giây khi tiếng to lên hoặc nhỏ đi, vẫn từng nấc.

## 0.4 (2027-01-01)

- Chế độ nhạc không còn chớp theo nhịp: độ sáng lên xuống chậm theo âm lượng to nhỏ, màu trôi ngẫu nhiên theo thời gian.
- Bật, tắt, đổi chế độ, đổi độ sáng tối đa và đổi vòng 270°/360° đều đi từ từ từng nấc, không nhảy.
- Sau khi tắt, đèn ở lại nấc sáng 1 thay vì mức cũ, để lần bật sau lên êm.
- Bỏ tùy chọn `--rate`.

## 0.3 (2027-01-01)

- Đèn tự chuyển màu vàng – trắng: trôi chậm khi màn toàn trắng, xám; ở chế độ nhạc thì đổi nấc theo nhịp bass. Tắt được trong menu hoặc bằng `--no-drift`.
- Chế độ màn hình bám màu tốt hơn: mảng màu đậm không còn bị nền trắng lấn át.
- Mỗi mục trong menu có icon riêng.

## 0.2 (2026-12-31)

- App menu bar: bật tắt, chọn chế độ, chỉnh độ sáng tối đa khi đang chạy.
- Icon app và biểu tượng trạng thái trên menu bar.
- Tự trả đèn khi màn ngủ, chạy lại khi màn thức.
- `--max` dùng được cho cả chế độ nhạc.

## 0.1 (2026-12-31)

- Đèn MoonHalo của BenQ RD320U đổi độ sáng, nhiệt màu và vòng 270°/360° theo hình trên màn.
- Chế độ `beat`: nháy đèn theo bass và nhịp trống của nhạc Mac đang phát.
- Dừng lại thì đèn tự về như cũ; `./halo restore` dùng khi app bị ngắt ngang.
- Giấy phép MIT; README ghi cách build bằng chứng chỉ riêng qua `HALO_SIGN_ID`.
