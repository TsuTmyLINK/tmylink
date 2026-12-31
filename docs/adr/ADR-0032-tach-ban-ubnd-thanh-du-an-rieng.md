# ADR-0032 - Bản dùng cho UBND tách thành dự án riêng, Tmy LINK ở lại TsuMIND

- **Trạng thái**: Chấp nhận 31/12/2026 (chủ dự án giao; agent chọn chi tiết theo ủy quyền).
- **Thay thế**: [ADR-0031](ADR-0031-chuyen-ve-he-ubnd-don-doc-van-ban.md).

## 1. Bối cảnh

ADR-0031 chuyển cả repo này về hệ UBND. Cùng ngày chủ dự án đổi hướng: giữ Tmy LINK trong hệ TsuMIND để phát triển tiếp sau này và giữ website ở `tsumind.com`;
hệ UBND có một dự án mới, tách biệt hoàn toàn, khởi đầu từ toàn bộ mã nguồn của Tmy LINK.

## 2. Quyết định

1. Dự án mới ở repo riêng tư của hệ UBND, có tên, mã app, khoá ký, kho tải, hạ tầng và lịch sử git riêng. Bản chép lấy từ `bca4f5a`.
2. Hai dự án không dùng chung khoá, máy chủ, tên miền hay kênh cập nhật. Không tự đồng bộ mã: bản vá cần cho cả hai thì làm riêng ở từng repo.
3. Repo này không còn việc nào của hệ UBND. Phase UB0-UB6 chuyển sang repo mới.
4. Chủ dự án sở hữu cả hai và cho dùng toàn bộ mã nguồn, nên bản chép không cần văn bản cấp phép riêng.

## 3. Phương án bị loại

| Phương án | Vì sao loại |
| --- | --- |
| Chuyển hẳn repo (ADR-0031) | Mất Tmy LINK và website của nó khỏi hệ TsuMIND |
| Một repo, hai bản dựng | Mỗi thay đổi phải thử cho cả hai; khoá và hạ tầng của cơ quan nằm lẫn với sản phẩm công khai |
| Fork trên GitHub | Fork của repo Public không để riêng tư được và giữ liên kết với repo gốc |

## 4. Hệ quả

- Phase PH1 và PR #236 vẫn tạm gác tới khi chủ dự án mở lại; `release_freeze` giữ nguyên.
- Lõi đăng nhập OIDC (`crates/tmylink-sync/src/dang_nhap.rs`) nằm lại trong mã nhưng chưa nơi nào gọi. Khi mở lại PH1 thì quyết giữ hay gỡ.
- Lỗ hổng tìm thấy ở một bên phải kiểm bên kia bằng tay.
