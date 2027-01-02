# PHIẾU HD-0342 - Bộ cài Windows bấm tối đa 3 lần

- **Mã phiếu**: HD-0342
- **Loại**: HD (đổi hợp đồng dùng chung)
- **Từ**: `tsumind-org/tsumind-standards` (phiên điều phối, máy `dell`)
- **Tới**: `tmylink`
- **Ngày**: 02/01/2027
- **Trạng thái**: MỞ
- **Hạn**: lần phát hành kế, chậm nhất 01/03/2027 (từ ngày đó cổng kiểm 5y báo trượt thay vì lưu ý)

## 1. Vì sao

Chủ dự án chốt ngày 02/01/2027: bộ cài và phần mềm cùng một kiểu phẳng, bộ cài tiếng Việt, tối đa 3 lần bấm (ADR-0074, HD-0339).
Chạy cổng mới trên repo này thì còn các điểm dưới đây.

## 2. Việc cần làm

- Tệp: `packaging/windows/tmylink.nsi`.
- Bỏ hai dòng `!insertmacro MUI_PAGE_WELCOME` và `MUI_PAGE_DIRECTORY`; cài chỗ khác thì chạy bộ cài kèm `/D=...`.
- Khai `MUI_HEADERIMAGE`, `MUI_HEADERIMAGE_BITMAP` (150x57) và `MUI_WELCOMEFINISHPAGE_BITMAP` (164x314), ảnh sinh từ logo của sản phẩm.
- Điều khoản nếu cần thì viết thành một câu kèm địa chỉ, không thêm màn.

## 3. Khuôn và cổng kiểm

- Khuôn: `templates/bo-cai/` của bộ quy ước; hướng dẫn: `docs/PACKAGING.md` mục 3.3. Có từ bản phát hành kế của bộ quy ước (PR #712).
- Kiểm: `python3 .standards/scripts/check-bo-cai.py --root .`

## 4. Tiêu chí xong

- [ ] Cổng kiểm bộ cài báo Đạt.
- [ ] Đếm trên Windows thật: từ mở tệp tới khi thấy cửa sổ phần mềm tối đa 3 lần bấm.

## 5. Bài học rút ra

- NSIS: bỏ một màn MUI của mẫu Tauri bằng `!macroundef` rồi khai macro trùng tên chỉ có `!undef MUI_PAGE_CUSTOMFUNCTION_PRE`, không phải ôm cả mẫu.

## 6. Kết quả (phiên nhận điền)

- **Đã làm**:
- **Ngày**:
