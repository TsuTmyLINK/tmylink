//! Đọc mã QR từ khung camera bằng Rust thuần (`rqrr`) - không SDK nhận dạng có mạng (ADR-0009 mục 3). Dùng cho mã kích hoạt đơn vị
//! (`unit_sync::unit_qr_scan_luma`).

/// Cạnh ảnh lớn nhất nhận để tìm mã QR (điểm ảnh).
const MAX_SCAN_SIDE: u32 = 4096;

/// Giải mã QR trong ảnh xám, trả nội dung mã đầu tiên `chap_nhan` nhận.
pub(crate) fn quet_qr(
    width: u32,
    height: u32,
    row_stride: u32,
    luma: &[u8],
    chap_nhan: impl Fn(&str) -> bool,
) -> Option<String> {
    if width == 0 || height == 0 || width > MAX_SCAN_SIDE || height > MAX_SCAN_SIDE || row_stride < width {
        return None;
    }
    let (w, h, stride) = (width as usize, height as usize, row_stride as usize);
    let need = stride.checked_mul(h - 1)?.checked_add(w)?;
    if luma.len() < need {
        return None;
    }
    let mut img = rqrr::PreparedImage::prepare_from_greyscale(w, h, |x, y| {
        luma.get(y * stride + x).copied().unwrap_or(255)
    });
    img.detect_grids()
        .into_iter()
        .filter_map(|g| g.decode().ok().map(|(_, s)| s))
        .find(|s| chap_nhan(s))
}

#[cfg(test)]
pub(crate) mod tests {
    /// Vẽ `text` thành ảnh xám 4 điểm/ô + viền 4 ô ⇒ (cạnh, ảnh). Dùng chung cho test quét QR ở `unit_sync`.
    pub(crate) fn ve_qr(text: &str) -> (u32, Vec<u8>) {
        let code = qrcode::QrCode::with_error_correction_level(text, qrcode::EcLevel::M).unwrap();
        let o = u32::try_from(code.width()).unwrap();
        let mau = code.to_colors();
        let s = (o + 8) * 4;
        let mut img = vec![255u8; (s * s) as usize];
        for y in 0..s {
            for x in 0..s {
                let (cx, cy) = (x / 4, y / 4);
                if (4..4 + o).contains(&cx)
                    && (4..4 + o).contains(&cy)
                    && mau[((cy - 4) * o + (cx - 4)) as usize] == qrcode::Color::Dark
                {
                    img[(y * s + x) as usize] = 0;
                }
            }
        }
        (s, img)
    }
}
