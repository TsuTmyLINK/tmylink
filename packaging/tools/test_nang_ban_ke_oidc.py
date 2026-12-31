import importlib.util
import json
import os
import pathlib
import unittest
from unittest import mock

TEP = pathlib.Path(__file__).with_name("nang_ban_ke_oidc.py")
_s = importlib.util.spec_from_file_location("nang_ban_ke_oidc", TEP)
oidc = importlib.util.module_from_spec(_s)
_s.loader.exec_module(oidc)

V = "26.12.2301"
MOI_TRUONG = {"ACTIONS_ID_TOKEN_REQUEST_URL": "https://gh.example/token?v=1", "ACTIONS_ID_TOKEN_REQUEST_TOKEN": "xin-token-gia"}
CFG = {"product": "tmylink", "channels": ["github"], "repo": "TsuTmyLINK/tmylink"}


class NangBanKeOidc(unittest.TestCase):
    def chay(self, tra_loi):
        """`tra_loi`: danh sách (mã, thân) cho từng lượt POST. Trả (kết quả hoặc lỗi, các lượt POST, địa chỉ xin token)."""
        post, xin, tra = [], [], iter(tra_loi)

        def http(method, url, headers=None, body=None, timeout=30):
            if url.startswith("https://gh.example/"):
                xin.append(url)
                return 200, json.dumps({"value": f"token-oidc-gia-{len(xin)}"})
            if method == "POST":
                post.append((url, headers, json.loads(body)))
                return next(tra)
            if url == mod.MANIFEST_URL:
                return 200, json.dumps({"products": {}})
            return 200, json.dumps({"tag_name": f"v{V}", "draft": False, "prerelease": False})

        mod = oidc.gan(oidc.nap(), http)
        try:
            kq = mod.run_channel(CFG, "github", V, "", http_fn=http, sleep=lambda _: None)
        except mod.Loi as e:
            kq = e
        return kq, post, xin

    def test_goi_dung_diem_va_header(self):
        with mock.patch.dict(os.environ, MOI_TRUONG):
            kq, post, xin = self.chay([(200, "{}")])
        self.assertEqual(kq, f"đã nâng github -> {V}")
        url, h, body = post[0]
        self.assertEqual(url, "https://tsumind.com/api/versions/raise-oidc/tmylink/github")
        self.assertEqual(h["x-versions-oidc"], "token-oidc-gia-1")
        self.assertNotIn("x-versions-token", h)
        self.assertEqual(body["latest"], V)
        self.assertTrue(xin[0].endswith("&audience=https%3A%2F%2Ftsumind.com%2Fapi%2Fversions%2Fraise-oidc"))

    def test_thu_lai_xin_token_moi(self):
        with mock.patch.dict(os.environ, MOI_TRUONG):
            _, post, _ = self.chay([(409, '{"error":"download_unverified"}'), (200, "{}")])
        self.assertEqual([p[1]["x-versions-oidc"] for p in post], ["token-oidc-gia-1", "token-oidc-gia-2"])

    def test_loi_khong_lo_token(self):
        with mock.patch.dict(os.environ, MOI_TRUONG):
            kq, _, _ = self.chay([(401, '{"error":"token-oidc-gia-1"}')])
        self.assertIsInstance(kq, Exception)
        self.assertIn("401", str(kq))
        self.assertNotIn("token-oidc-gia", str(kq))

    def test_thieu_quyen_id_token(self):
        with mock.patch.dict(os.environ, {k: "" for k in MOI_TRUONG}):
            kq, post, _ = self.chay([])
        self.assertIn("id-token: write", str(kq))
        self.assertEqual(post, [])


if __name__ == "__main__":
    unittest.main()
