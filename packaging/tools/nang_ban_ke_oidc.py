#!/usr/bin/env python3
"""Nâng bản kê bằng token OIDC của GitHub Actions: chạy `.standards/scripts/nang-ban-ke.py` nguyên logic, chỉ đổi cách xác thực.

Tham số như `nang-ban-ke.py`. Cần `permissions: id-token: write` và `environment: versions`. Máy chủ nhận repo theo ID số
(`versionsRaiseOidc.ts` của website chính), nên không có bí mật dài hạn để giữ hay xoay. Bỏ tệp này khi bộ quy ước hỗ trợ OIDC.
"""
import importlib.util
import json
import os
import pathlib
import sys
import urllib.parse

sys.dont_write_bytecode = True  # không sinh __pycache__ trong bản sao quy ước

GOC = pathlib.Path(__file__).resolve().parents[2] / ".standards/scripts/nang-ban-ke.py"
ENDPOINT = "https://tsumind.com/api/versions/raise-oidc"  # cũng là `audience` máy chủ đòi


def nap():
    spec = importlib.util.spec_from_file_location("nang_ban_ke", GOC)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def xin_token(mod, http_fn):
    url, xin = os.environ.get("ACTIONS_ID_TOKEN_REQUEST_URL", ""), os.environ.get("ACTIONS_ID_TOKEN_REQUEST_TOKEN", "")
    if not url.startswith("https://") or not xin:
        raise mod.Loi("không xin được token OIDC: job thiếu `permissions: id-token: write`")
    st, t = http_fn("GET", f"{url}&audience={urllib.parse.quote(ENDPOINT, safe='')}", {"authorization": f"Bearer {xin}"})
    try:
        token = json.loads(t).get("value") if st == 200 else None
    except (ValueError, AttributeError):
        token = None
    if not isinstance(token, str) or not token:
        raise mod.Loi(f"GitHub không cấp token OIDC (HTTP {st})")  # không in thân trả lời
    return token


def http_oidc(mod, http_fn):
    """POST nâng kèm token mới xin: token sống ngắn hơn chuỗi thử lại của `raise_latest`."""

    def gui(method, url, headers=None, body=None, **kw):
        token = xin_token(mod, http_fn)
        che = mod.che_bang(token)
        h = {k: v for k, v in (headers or {}).items() if k != "x-versions-token"}
        try:
            st, t = http_fn(method, url, {**h, "x-versions-oidc": token}, body, **kw)
        except mod.Loi as e:
            raise mod.Loi(che(str(e))) from None
        return st, che(t)

    return gui


def gan(mod, http_fn=None):
    goc, gui = mod.raise_latest, http_oidc(mod, http_fn or mod.http)
    mod.ENDPOINT = ENDPOINT
    mod.raise_latest = lambda cfg, channel, version, url, _token, _http, *a, **kw: goc(cfg, channel, version, url, "oidc", gui, *a, **kw)
    return mod


if __name__ == "__main__":
    for luong in (sys.stdout, sys.stderr):
        luong.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(gan(nap()).main(sys.argv[1:]))
