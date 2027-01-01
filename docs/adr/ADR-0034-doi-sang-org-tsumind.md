# ADR-0034: Repo dời sang `tsumind-org/tmylink`

- Trạng thái: chấp nhận (chủ dự án quyết và tự chuyển ngày 01/01/2027)
- Thay phần tên kho của ADR-0003 mục 2a, 2đ

## 1. Bối cảnh

Bản cho hệ UBND đã là dự án riêng (ADR-0032). Tmy LINK thuộc hệ TsuMIND nên không còn lý do nằm ở org riêng `TsuTmyLINK`.

## 2. Quyết định

- Kho mã là `tsumind-org/tmylink`. Địa chỉ trong mã, CI, website, tài liệu hiện hành đổi theo. CODEOWNERS dùng `@tsumind-org/maintainers`.
- Org `TsuTmyLINK` để trống, `MUST NOT` xoá và `MUST NOT` tạo repo tên `tmylink` hay `tsutmylink` ở đó: URL cũ trong bản kê, Scoop
  và các liên kết tải đã công bố chạy nhờ chuyển hướng của GitHub, và chứng thực build của các bản cũ chỉ còn ở org đó. Bản tới `v26.12.2301` vốn không
  cập nhật một chạm sang gói tên `tmylink_*` (ADR-0033), nên chuyển hướng không đổi điều này.
- Giữ nguyên: lịch sử, ADR cũ, dữ liệu mẫu đã ký, hồ sơ antivirus của `v26.12.2301`, khoá gỡ cài và mục Run `TsuTmyLINK`, tài nguyên Cloudflare `tsutmylink*`.

## 3. Hệ quả

- Đối chiếu sau khi dời: Environment, người duyệt, tên secret, biến, luật nhánh, Release còn đủ. Mất danh sách được vượt của luật thẻ
  `release-tags-admin-only` (không ai tạo được thẻ `v*`) và quyền của team cũ. Cả hai đã đặt lại
  ngày 01/01/2027: vai trò Repository admin được vượt (`always`), team `maintainers` quyền Write.
- Chứng thư Sigstore của bản mới mang tên org mới; khuôn kiểm ở `docs/vi/PHAT-HANH.md` nhận cả các tên cũ.
- Chứng thực build (`gh attestation`) của bản cũ không dời theo repo: kiểm bằng `--owner TsuTmyLINK`.
- Máy chủ bản kê đang ghim ID chủ cũ (`versionsRaiseOidc.ts` của `tsumind-org/tsumind`) nên CHƯA nhận repo ở org mới. Phải đổi và triển khai trước bản
  phát hành kế (phiếu kênh #50).
- Trang GitHub Pages theo org cũ không được chuyển hướng; website chính là `tmylink.tsumind.com`.
