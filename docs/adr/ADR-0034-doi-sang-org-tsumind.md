# ADR-0034: Repo dời sang `tsumind-org/tmylink`

- Trạng thái: chấp nhận (chủ dự án quyết và tự chuyển ngày 01/01/2027)
- Thay phần tên kho của ADR-0003 mục 2a, 2đ

## 1. Bối cảnh

Bản cho hệ UBND đã là dự án riêng (ADR-0032). Tmy LINK thuộc hệ TsuMIND nên không còn lý do nằm ở org riêng `TsuTmyLINK`.

## 2. Quyết định

- Kho mã là `tsumind-org/tmylink`. Địa chỉ trong mã, CI, website, tài liệu hiện hành đổi theo. CODEOWNERS dùng `@tsumind-org/maintainers`.
- Org `TsuTmyLINK` để trống, `MUST NOT` xoá và `MUST NOT` tạo repo tên `tmylink` hay `tsutmylink` ở đó: bản đã phát hành tải gói cập nhật qua tên cũ nhờ
  chuyển hướng của GitHub. Mất tên đó thì bản cũ không tự cập nhật được nữa (chữ ký gói vẫn chặn gói giả).
- Giữ nguyên: lịch sử, ADR cũ, dữ liệu mẫu đã ký, hồ sơ antivirus của `v26.12.2301`, khoá gỡ cài và mục Run `TsuTmyLINK`, tài nguyên Cloudflare `tsutmylink*`.

## 3. Hệ quả

- Đối chiếu sau khi dời: Environment, người duyệt, tên secret, biến, luật nhánh, Release còn đủ. Mất danh sách được vượt của luật thẻ
  `release-tags-admin-only` (không ai tạo được thẻ `v*`) và quyền của team cũ. Cả hai chờ chủ dự án đặt lại, ghi ở `logs/STATE.md`.
- Chứng thư Sigstore của bản mới mang tên org mới; khuôn kiểm ở `docs/vi/PHAT-HANH.md` nhận cả các tên cũ.
- Trước bản phát hành kế: kiểm máy chủ bản kê có nhận danh tính OIDC `tsumind-org/tmylink`.
- Trang GitHub Pages theo org cũ không được chuyển hướng; website chính là `tmylink.tsumind.com`.
