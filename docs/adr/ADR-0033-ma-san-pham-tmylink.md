# ADR-0033: Mã sản phẩm và tên tệp gói đổi sang `tmylink`

- Trạng thái: chấp nhận, 01/01/2027. Nối tiếp ADR-0003 mục 2đ (đổi tên repo), ADR-0027 (tên hiển thị).

## 1. Quyết định

- Mã sản phẩm app đọc trên bản kê phiên bản, tên tệp gói `tmylink_<V>_...`, tên gói Scoop, mã gói Store đổi từ `tsutmylink` sang `tmylink`.
- Mỗi bản phát hành nâng bản kê ở cả hai mã: `app-integrity.json` (`tmylink`) và `packaging/ban-ke-ma-cu.json` (`tsutmylink`). Bản tới
  `v26.12.2301` chỉ đọc mã cũ, bỏ mã cũ là cổng cập nhật của chúng ngừng chạy mà không báo lỗi.
- Giữ `tsutmylink`: tài nguyên Cloudflare, `san_pham` của Danh bạ đã ký, `dinh_dang` bản sao lưu, `product` trong `network-egress.json`.
  Giữ `TsuTmyLINK` ở khoá gỡ cài và khởi động cùng Windows, để bộ cài mới nhận ra bản cũ.

## 2. Hệ quả

- Bản tới `v26.12.2301` cài bằng bộ cài hoặc APK tìm mô tả gói theo tên tệp cũ nên không cập nhật một chạm được sang bản mới: vẫn thấy yêu cầu cập nhật, phải tải từ
  trang phát hành. Chấp nhận vì sản phẩm chưa có người dùng thực tế; không đăng thêm bộ tệp tên cũ.
- Mục `tmylink` trên bản kê xuất hiện ở lượt `Kenh phat hanh` đầu tiên sau khi gộp. Cổng `--kiem-da-noi` của `release.yml` chặn phát hành
  nếu mục đó chưa có.
- `scoop-bucket` cần thêm `bucket/tmylink.json` ở bản kế; mục `tsutmylink` cũ trỏ sang tệp tên mới. Máy cài gói Scoop tên
  cũ vẫn cập nhật qua Scoop: app nhận cả hai tên thư mục và chạy `scoop update` đúng gói đang cài.
  Hai tệp trong bucket phải cập nhật cùng lúc: app đọc `latest` của mã mới, tệp cũ chậm hơn thì app khoá mà chưa có bản để cập nhật.
- Mẫu `data/updater/mau` ký lại bằng khoá dùng một lần, không giữ khoá riêng. Khoá updater và khoá ký APK không đổi.
