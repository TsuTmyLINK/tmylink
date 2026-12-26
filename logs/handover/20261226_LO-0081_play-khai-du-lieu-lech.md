# PHIẾU TRAO ĐỔI LIÊN DỰ ÁN - Tờ An toàn dữ liệu của Google Play khai chưa đúng với app hiện nay

- **Mã phiếu**: LO-0081
- **Từ**: tsumind-org/tsumind-standards (phiên điều phối) - **Đến**: tsutmylink
- **Thời điểm**: 26/12/2026
- **Trạng thái**: ĐÓNG (27/12/2026)
- **Ưu tiên / hạn**: vừa - trước lần nộp Google Play đầu tiên; cổng 5u chặn merge từ 01/02/2027
- **AKB**: không

## 1. Bối cảnh

`docs/store/google-play.md` dòng 62 trả lời **No** cho câu app có thu thập hay chia sẻ dữ liệu người dùng. Câu này viết ngày 06/12/2026, trước khi app có
máy chủ làm việc nhóm (`org_workspace` trong `network-egress.json`). Hồ sơ chưa gửi nên chưa có khai sai công khai.

## 2. Việc / đề xuất cụ thể

- [x] Đọc lại trang trợ giúp 10787469 trong phiên sửa, rồi khai "Có" và liệt kê từng loại dữ liệu app gửi lên máy chủ làm việc nhóm, theo mã.
- [x] Sửa cả `docs/store/IDENTITY.md` dòng 27, đang ghi "Không thu thập, không chia sẻ dữ liệu".
- [x] Rà dòng 63 (xoá dữ liệu) và 64 (tài khoản do đơn vị cấp) cùng lượt.
- [ ] Trang quyền riêng tư phải khớp tờ khai mới. Chuyển sang PLAN Phase CN6, làm cùng bản phát hành có chế độ Đơn vị.

## 3. Bằng chứng

`check-store-declarations.py` bản `v13.167.0` (PR tsumind-standards #597) chạy trên repo này:

```text
LỆCH: google-play.md:62: khai không thu thập dữ liệu, nhưng network-egress.json có org_workspace
LỆCH: IDENTITY.md:27: khai không thu thập dữ liệu, nhưng network-egress.json có org_workspace
```

## 4. Bài học rút ra

- Thêm đường mạng gửi dữ liệu người dùng thì sửa tờ khai cửa hàng trong cùng PR (`STORE_SUBMISSION.md` mục 3.1 điểm 7).

## 6. Tiêu chí xong

- Lệnh ở mục 3 báo khớp; mỗi loại dữ liệu khai có nguồn là tệp và dòng mã.

## 7. Kết quả (phiên nhận điền)

- **Đã làm**: tờ khai "Yes", tám loại dữ liệu kèm nguồn mã (`docs/store/google-play.md` mục 2a), sửa dòng xoá dữ liệu, tài khoản, App access, IARC và `IDENTITY.md`. `/privacy/` chưa đổi: bản công khai
  chưa có chế độ Đơn vị nên trang đang đúng, và đã trỏ sang `/rieng-tu-don-vi/`; sửa cùng lúc phát hành (PLAN CN6).
- **Ngày**: 27/12/2026
- **Ghi chú cho phiên gửi**: cổng ghim ở repo này báo khớp; chưa chạy được bản `v13.167.0`.
