# Sổ quét VirusTotal và báo nhầm

Chuẩn: `.standards/docs/DISTRIBUTION_TRUST.md` mục 3. Phiếu gốc: HD-0322.

## Cách quét

- **Bản mới**: job `virustotal` trong `.github/workflows/release.yml` quét bộ cài, bản portable và hai APK khi Release còn là nháp, rồi ghi
  bảng kết quả vào ghi chú. Có hãng gắn cờ thì job đỏ; Release vẫn là nháp, không công bố tới khi xử lý xong.
- **Bản đã công bố**: chạy tay workflow `virustotal.yml` với thẻ cần quét. Workflow này không gỡ Release và không sửa ghi chú.
- Cả hai cần secret `VT_API_KEY` ở cấp repo. Chưa có khoá thì job báo "bỏ qua" và vẫn xanh: **xanh không có nghĩa là sạch**, phải đọc bảng.
- Tệp gửi lên VirusTotal thì đối tác của họ tải được. Chỉ gửi tệp đúng như bản công khai; không gửi gói cấu hình, bản sao lưu hay tệp của đơn vị.
- Một tệp quét lỗi hoặc hết giờ thì job đỏ và không có bảng: chạy lại job, tệp đã quét xong được dùng lại kết quả.
- Dưới 30 engine cho kết luận mà không có cờ thì chưa coi là sạch: job đỏ, chạy lại sau.
- VirusTotal trả 404 là chưa quét, không phải sạch. Kết quả đi theo mã băm: bản mới phải quét lại từ đầu.
- Có cờ mới: nộp báo nhầm trong 48 giờ, ghi vào bảng thứ hai.

## Kết quả quét

| Bản | Tệp | SHA-256 | Ngày | Kết quả |
| --- | --- | --- | --- | --- |
| 26.12.2301 | `windows-x64-setup.exe` | `6cd1f13036f99cd0145d6d20c74e9875e40563635c48d51c6474ebf0e1872b68` | 30/12/2026 | Chưa từng quét (404, theo HD-0322) |
| 26.12.2301 | `windows-x64-portable.zip` | `c3ad32e73cae117a87d07c68dc3b402f7e729f6ecbc1f5b6fd29a99b5afbb766` | | Chưa kiểm |
| 26.12.2301 | `android-arm64.apk` | `5b5c895ff3b82c49f9b05dbf7773f8dba57b65031dc3ce9f69e518376fb9fee5` | | Chưa kiểm |
| 26.12.2301 | `android-universal.apk` | `11c59ed125a16bd2de7277be2ef83e88d8b0108d0f33613e2f02c6c9adbf0519` | | Chưa kiểm |

## Hồ sơ báo nhầm

| Bản | Tệp | Hãng và tên nhận diện | Ngày nộp | Mã hồ sơ | Trạng thái |
| --- | --- | --- | --- | --- | --- |
