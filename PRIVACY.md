# Quyền riêng tư

Bản chính thức, luôn cập nhật, ở website:

- Dùng app trên máy: <https://tmylink.tsumind.com/privacy/>
- Chế độ Đơn vị (dữ liệu trên máy chủ): <https://tmylink.tsumind.com/rieng-tu-don-vi/>

Tóm tắt: dùng một mình thì dữ liệu chỉ nằm trong cơ sở dữ liệu mã hoá trên máy. Khi kích hoạt chế độ Đơn vị bằng mã do đơn vị cấp, văn bản và
việc của đơn vị lưu trên máy chủ thuê của Cloudflare, đặt ngoài Việt Nam; đơn vị quyết định ai được xem và khi nào xoá.

Trên Android, sau khi kích hoạt chế độ Đơn vị, app được đánh thức qua Firebase Cloud Messaging của Google. Tin đánh thức chỉ chở một chuỗi ngẫu nhiên, không
có tên hay nội dung văn bản.

Danh sách mọi kết nối mạng của app: `network-egress.json`.
