# ADR-0029 - Lãnh đạo xem trạng thái hệ thống của người trong phạm vi phụ trách

- **Trạng thái**: Chấp nhận 26/12/2026. Chủ dự án quyết: lãnh đạo là người quản lý có thẩm quyền nên được xem trạng thái hệ thống của người khác; ủy quyền chọn cách làm. Thi hành ở Phase **CN5B**.
- **Sửa**: ADR-0007 mục 2 điều 6 (kết quả chỉ ở máy) và ADR-0028 mục 2.1, 2.5, 2.7 (lựa chọn và kết quả không rời máy), CHỈ trong phạm vi dưới đây. Mọi phần khác của hai ADR giữ nguyên.
- **Liên quan**: ADR-0008 (dữ liệu ở thiết bị), ADR-0022 (chế độ Đơn vị, quyền theo vai trò).

## 1. Bối cảnh

Người phụ trách một hệ thống biết nó đang chậm hay lỗi nhờ thẻ trạng thái trên máy mình. Lãnh đạo cần thấy điều đó cho cả phạm vi mình phụ trách để chỉ đạo, không phải hỏi từng người.
Kết quả kiểm hiện không rời máy, nên muốn lãnh đạo xem được thì phải gửi một phần lên máy chủ đơn vị.

## 2. Quyết định

1. **Ai xem**: chỉ vai trò `lanh_dao`, và chỉ xem người có vai trò thấp hơn (lãnh đạo không xem lãnh đạo khác). Lãnh đạo không gán phụ trách xem toàn đơn vị; có danh sách phụ trách thì chỉ xem người
   đang thuộc các bộ phận đó, tính lại theo bộ phận hiện tại ở mỗi lần đọc. Ai cũng xem được bản của chính mình. Quyền ghi trong `quyen.json`, máy chủ thi hành.
2. **Gửi gì**: với mỗi hệ thống vừa thuộc "của tôi", vừa thuộc danh bạ có chữ ký, vừa đang bật giám sát: mã hệ thống, trạng thái (hoạt động, chậm, không truy cập được), thời điểm kiểm **làm tròn xuống
   giờ**. Máy chủ từ chối mã không đúng khuôn mã của danh bạ.
   **Không gửi**: liên kết, mục tự thêm, mục của gói cấu hình, thời gian phản hồi, lịch sử kiểm, địa chỉ mạng, việc ai mở hệ thống nào lúc nào.
3. **Công tắc riêng, tắt mặc định**: "Cho lãnh đạo phụ trách xem trạng thái hệ thống của tôi", tách khỏi giám sát, chỉ có ở chế độ Đơn vị. Bật thì hộp nêu rõ ai xem và gửi gì. Đồng ý được nhớ theo từng cặp
   (tài khoản, máy) và không đồng bộ qua TsuLink hay sao lưu, nên máy mới, tài khoản mới, máy vào đơn vị sau khi đã bật giám sát đều phải hỏi lại. Chọn thêm hệ thống sau khi đồng ý thì không hỏi lại, nhưng
   thẻ trạng thái luôn ghi "Lãnh đạo phụ trách xem được".
4. **Khi nào gửi**: khi trạng thái đổi (hai lần gửi cách nhau ít nhất 30 phút), và nhiều nhất một lần mỗi 6 giờ khi không đổi. Lượt kiểm của một máy gộp thành một yêu cầu.
5. **Giữ gì, bao lâu**: chỉ bản mới nhất cho mỗi bộ (tài khoản, thiết bị, hệ thống); lưu một dòng mỗi thiết bị để mỗi lần gửi chỉ ghi một dòng. Khi đọc, máy chủ lấy dòng mới nhất trong các máy của một người. Xoá khi: quá 7 ngày không cập nhật; tắt công tắc, tắt giám
   sát hoặc bỏ chọn (chỉ dòng của máy đó; mất mạng thì gửi lệnh xoá khi có lại, trễ nhất là hết 7 ngày); thu hồi thiết bị; khoá, xoá tài khoản; ngừng đơn vị.
   Bảng này bị loại tường minh khỏi `thay_doi`, bản sao lưu và bản xuất, có test. Bản khôi phục theo thời điểm của Cloudflare vẫn còn dữ liệu đã xoá tối đa 30 ngày, như mọi bảng khác (`DATA_MAP.md`).
6. **Lãnh đạo thấy gì**: gộp theo hệ thống trước (hệ thống nào đang lỗi, bao nhiêu người báo, lúc nào), rồi mới tới từng người. Người không có dòng nào hiện "Chưa có dữ liệu", không suy ra lý do. Màn này ghi rõ
   đây là tình trạng của hệ thống nhìn từ máy người dùng, **không phải đánh giá công việc của người đó**.

## 3. Phương án bị loại

| Phương án | Vì sao loại |
| --- | --- |
| Máy chủ tự kiểm các hệ thống | Kiểm từ ngoài không thấy hệ thống trong mạng chuyên dùng; vẫn trái ADR-0007 mục 5 |
| Máy lãnh đạo tự kiểm mọi hệ thống của cấp dưới | Vẫn phải gửi danh sách của từng người, thêm tải lên hệ thống nhà nước, và chỉ cho thấy góc nhìn của máy lãnh đạo |
| Bật giám sát là tự chia sẻ | Người muốn theo dõi cho riêng mình không có cách nào khác ngoài tắt hẳn |
| Gửi cả lịch sử và thời gian phản hồi | Cho biết giờ mở máy của từng người, vượt nhu cầu chỉ đạo |
| Cho cả trưởng bộ phận xem | Chủ dự án chỉ quyết cho lãnh đạo; thêm sau được bằng một dòng quyền |

## 4. Hệ quả và điều kiện trước khi phát hành

- Đây là dữ liệu cá nhân mới trên máy chủ (ai phụ trách hệ thống nào). Phải sửa cùng lúc: `dong-bo.md`, `quyen.json`, `DATA_MAP.md`, `THREAT_MODEL.md`, `network-egress.json`, `/privacy`, `/rieng-tu-don-vi/`, điều khoản và
  mẫu thoả thuận xử lý dữ liệu, khai An toàn dữ liệu trên Play. Căn cứ xử lý (phục vụ nhiệm vụ của đơn vị,
  đơn vị là bên kiểm soát) ghi trong `DATA_MAP.md` và `docs/phap-ly/`.
- Mọi câu nói dữ liệu không rời máy phải đúng khi công tắc đang bật: `mineHelp`, `mineLastChecked`, `monitorSettingHelp`, `dashHealthHint`.
- Máy chủ triển khai trước app. App gặp máy chủ cũ thì không gửi và không hiện màn của lãnh đạo.
- Lượt ghi: 2 dòng mỗi lần gửi, khoảng 3 200 dòng/ngày cho 200 máy, có trần theo máy và theo đơn vị (`dong-bo.md` mục 3d).
- Gửi bằng điểm cuối riêng, không qua lệnh đồng bộ: mỗi lệnh để lại dòng kiểm toán 12 tháng, trái mục 2.5. Lãnh đạo và quản trị không gửi được, vì không ai được xem bản của họ.
- Chế độ Trên máy không đổi: không gửi gì.
