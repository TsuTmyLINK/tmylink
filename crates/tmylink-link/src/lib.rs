//! Sao lưu, khôi phục `.tsubak` của sổ chế độ Trên máy (ADR-0010).
//!
//! Tên crate còn từ thời đồng bộ thiết bị TsuLink (ADR-0008), đã gỡ 27/12/2026 (TT7 mốc B): không còn cổng mạng nội bộ, ghép đôi hay
//! phụ thuộc `tsulink`. Đồng bộ nhiều máy là việc của chế độ Đơn vị (`tmylink-sync`, ADR-0022).

pub mod backup;

/// Mã sản phẩm ghi trong tệp `.tsubak` (bản sao lưu của app khác bị từ chối). KHÔNG đổi: đổi là không mở được bản sao lưu cũ.
pub const APP_ID: &str = "tmylink";
