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
| 26.12.2301 | `windows-x64-setup.exe` | `6cd1f13036f99cd0145d6d20c74e9875e40563635c48d51c6474ebf0e1872b68` | 30/12/2026 | **1 hãng gắn cờ**: Trapmine `malicious.moderate.ml.score` ([báo cáo](https://www.virustotal.com/gui/file/6cd1f13036f99cd0145d6d20c74e9875e40563635c48d51c6474ebf0e1872b68)) |
| 26.12.2301 | `windows-x64-portable.zip` | `c3ad32e73cae117a87d07c68dc3b402f7e729f6ecbc1f5b6fd29a99b5afbb766` | 30/12/2026 | Không có cờ ([báo cáo](https://www.virustotal.com/gui/file/c3ad32e73cae117a87d07c68dc3b402f7e729f6ecbc1f5b6fd29a99b5afbb766)) |
| 26.12.2301 | `android-arm64.apk` | `5b5c895ff3b82c49f9b05dbf7773f8dba57b65031dc3ce9f69e518376fb9fee5` | 30/12/2026 | Không có cờ ([báo cáo](https://www.virustotal.com/gui/file/5b5c895ff3b82c49f9b05dbf7773f8dba57b65031dc3ce9f69e518376fb9fee5)) |
| 26.12.2301 | `android-universal.apk` | `11c59ed125a16bd2de7277be2ef83e88d8b0108d0f33613e2f02c6c9adbf0519` | 30/12/2026 | Không có cờ ([báo cáo](https://www.virustotal.com/gui/file/11c59ed125a16bd2de7277be2ef83e88d8b0108d0f33613e2f02c6c9adbf0519)) |

Lượt quét: GitHub Actions `52683363287`. Lượt này đỏ vì có cờ ở bộ cài; ba tệp còn lại đều có từ 30 engine kết luận trở lên và không có cờ (số chính xác
ở trang báo cáo).

## Hồ sơ báo nhầm

| Bản | Tệp | Hãng và tên nhận diện | Ngày nộp | Mã hồ sơ | Trạng thái |
| --- | --- | --- | --- | --- | --- |
| 26.12.2301 | `windows-x64-setup.exe` | Trapmine `malicious.moderate.ml.score` | 30/12/2026 | chưa có (thư) | Đã gửi thư ở dưới (chủ dự án đồng ý); chờ trả lời |

## Nhận định về cờ Trapmine (30/12/2026)

- Nhiều khả năng là báo nhầm, chưa phải kết luận: nhãn là điểm học máy, không nêu họ mã độc; bản portable không bị gắn cờ; Trapmine
  cũng gắn nhãn điểm học máy cho bộ cài của `tsucwico`, `tsuguard`, `tsutramon`.
- Đã kiểm: mã băm tệp tải từ Release khớp; `gh attestation verify` đạt, tệp do `release.yml` dựng từ thẻ `v26.12.2301`, commit `3cb6e19`.
- Chưa kiểm: quét riêng từng tệp bên trong bộ cài.
- Kênh có thể sắp ngừng: danh sách False-Positive-Center trên GitHub ghi Trapmine "Concluding operations December 31", không nêu năm.

### Thư gửi Trapmine

Nơi nhận: `fp@trapmine.com`. Thư viết tiếng Anh vì hãng ở nước ngoài.

Tiêu đề: `False positive report: Tmy LINK 26.12.2301 installer (malicious.moderate.ml.score)`

```text
Hello Trapmine team,

I am the developer of Tmy LINK. Your engine on VirusTotal flags our installer, and we believe this is a false positive. Could you please review it?

File: tsutmylink_26.12.2301_windows-x64-setup.exe (NSIS installer, 16,402,237 bytes)
SHA-256: 6cd1f13036f99cd0145d6d20c74e9875e40563635c48d51c6474ebf0e1872b68
Detection: malicious.moderate.ml.score
Report: https://www.virustotal.com/gui/file/6cd1f13036f99cd0145d6d20c74e9875e40563635c48d51c6474ebf0e1872b68
Download: https://github.com/TsuTmyLINK/tsutmylink/releases/tag/v26.12.2301

Tmy LINK is a free desktop application for office staff: a directory of work websites, document tracking and reminders. Its network use is limited to checking for and downloading updates, downloading a signed website directory, checking the availability of websites the user chooses to monitor, and syncing with the user's own paired devices over the local network. It sends no telemetry. The installer is not Authenticode-signed. It was built by GitHub Actions from the public source, and its provenance can be checked with:
gh attestation verify <file> --repo TsuTmyLINK/tsutmylink

Source code: https://github.com/TsuTmyLINK/tsutmylink
Website: https://tmylink.tsumind.com

Thank you,
TsuMIND
```
