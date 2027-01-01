"""Hai cấu hình nâng bản kê (ADR-0033) phải khớp nhau: thiếu một mã thì cổng cập nhật của một nhóm bản ngừng chạy mà không báo lỗi."""
import json
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def doc(p: str) -> dict:
    return json.loads((ROOT / p).read_text(encoding="utf-8"))


class HaiMa(unittest.TestCase):
    def test_hai_cau_hinh_khop_nhau(self) -> None:
        moi, cu, goi = doc("app-integrity.json"), doc("packaging/ban-ke-ma-cu.json"), doc("packaging/package.json")
        self.assertEqual((moi["product"], cu["product"]), ("tmylink", "tsutmylink"))
        self.assertEqual(moi["product"], goi["name"])
        self.assertLessEqual(set(cu["channels"]), set(moi["channels"]))
        self.assertIn("github", cu["channels"])
        s = [d["version_raise"]["scoop"] for d in (moi, cu)]
        self.assertEqual([x["manifest"] for x in s], ["tmylink", "tsutmylink"])
        tep = {a["file"] for a in goi["assets"].values()}
        for x in s:
            self.assertIn(x["asset"], tep)

    def test_workflow_nang_va_kiem_ca_hai(self) -> None:
        w = (ROOT / ".github/workflows/kenh-phat-hanh.yml").read_text(encoding="utf-8")
        self.assertEqual(w.count("for c in app-integrity.json packaging/ban-ke-ma-cu.json; do"), 2)
        self.assertEqual(w.count("python3 -I "), w.count('--config "$c"'))

    def test_workflow_nang_bang_oidc(self) -> None:
        w = (ROOT / ".github/workflows/kenh-phat-hanh.yml").read_text(encoding="utf-8")
        self.assertIn("python3 -I .standards/scripts/nang-ban-ke.py --channel tu-dong", w)
        self.assertIn("\n      id-token: write", w)
        self.assertIn("\n    environment: versions\n", w)
        self.assertNotIn("TSU_VERSIONS_TOKEN:", w)  # có biến này thì script dùng lại bí mật cũ


if __name__ == "__main__":
    unittest.main()
