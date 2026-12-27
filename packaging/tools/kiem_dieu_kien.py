#!/usr/bin/env python3
"""Chặn phát hành bản có chế độ Đơn vị khi chưa đủ điều kiện ADR-0044 mục 2.3 của bộ quy ước.

release.yml gọi ở job đầu tiên, trước mọi bước dựng và ký, cho cả bản thử (-beta.N, -rc.N). Điều kiện ghi ở
data/phat-hanh/dieu-kien-don-vi.json: chỉ đổi `dat` thành true khi việc đã xong thật, kèm ngày và bằng chứng (đường dẫn trong repo
hoặc câu mô tả nơi giữ hồ sơ; không ghi dữ liệu cá nhân). Thiếu tệp, sai khuôn hay thiếu mục đều coi là chưa đạt.
"""
from __future__ import annotations

import datetime as dt
import json
import pathlib
import sys

TEP = pathlib.Path(__file__).resolve().parents[2] / "data" / "phat-hanh" / "dieu-kien-don-vi.json"
BAT_BUOC = ("noi_luu_du_lieu", "ho_so_phap_ly", "cong_bo_rieng_tu", "ra_doc_lap_w1_w8")


def kiem(du_lieu: object, hom_nay: dt.date) -> list[str]:
    """Danh sách lý do chưa được phát hành; rỗng là đạt."""
    if not isinstance(du_lieu, dict) or du_lieu.get("v") != 1 or not isinstance(du_lieu.get("dieu_kien"), list):
        return ["tệp điều kiện sai khuôn"]
    muc = du_lieu["dieu_kien"]
    if not all(isinstance(m, dict) for m in muc):
        return ["tệp điều kiện sai khuôn"]
    ma = [m.get("ma") for m in muc]
    if len(ma) != len(BAT_BUOC) or any(ma.count(b) != 1 for b in BAT_BUOC):
        return [f"tệp điều kiện phải có đúng các mục: {', '.join(BAT_BUOC)}"]
    loi = []
    for m in muc:
        ten = f"{m['ma']}: {m.get('noi_dung', '')}"
        if m.get("dat") is not True:
            loi.append(f"{ten} - chưa đạt")
            continue
        try:
            ngay = dt.date.fromisoformat(m.get("ngay"))
        except (TypeError, ValueError):
            loi.append(f"{ten} - thiếu ngày (YYYY-MM-DD)")
            continue
        if ngay > hom_nay:
            loi.append(f"{ten} - ngày {ngay} ở tương lai")
        bang_chung = m.get("bang_chung")
        if not isinstance(bang_chung, str) or not bang_chung.strip():
            loi.append(f"{ten} - thiếu bằng chứng")
    return loi


def main() -> int:
    try:
        du_lieu = json.loads(TEP.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        print(f"::error::Không đọc được {TEP.name}: {type(e).__name__}")
        return 1
    # Runner chạy giờ UTC; cộng 7 giờ để ngày ghi theo giờ Việt Nam không bị coi là tương lai.
    hom_nay = (dt.datetime.now(dt.timezone.utc) + dt.timedelta(hours=7)).date()
    loi = kiem(du_lieu, hom_nay)
    for x in loi:
        print(f"::error::Chưa được phát hành bản có chế độ Đơn vị (ADR-0044 mục 2.3): {x}")
    if not loi:
        print("Đủ điều kiện phát hành bản có chế độ Đơn vị.")
    return 1 if loi else 0


if __name__ == "__main__":
    sys.exit(main())
