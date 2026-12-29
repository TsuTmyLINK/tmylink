#!/usr/bin/env python3
"""Test cổng điều kiện phát hành (kiem_dieu_kien.py) và việc release.yml thật sự gọi cổng này."""
from __future__ import annotations

import copy
import datetime as dt
import importlib.util
import json
import pathlib
import re
import unittest

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("kiem_dieu_kien", HERE / "kiem_dieu_kien.py")
kd = importlib.util.module_from_spec(spec)
spec.loader.exec_module(kd)

NAY = dt.date(2027, 1, 2)
DU = {
    "v": 1,
    "dieu_kien": [{"ma": m, "noi_dung": "x", "dat": True, "ngay": "2027-01-02", "bang_chung": "docs/THREAT_MODEL.md"} for m in kd.BAT_BUOC],
}

# YAML nhận cả `"if":` và `if :`.
KHOA_IF_JOB = r"""(?m)^    ["']?if["']?\s*:"""


class KiemDieuKien(unittest.TestCase):
    def doi(self, **k):
        d = copy.deepcopy(DU)
        d["dieu_kien"][0].update(k)
        return kd.kiem(d, NAY)

    def test_du_thi_dat(self):
        self.assertEqual(kd.kiem(DU, NAY), [])

    def test_mot_muc_hong_la_chan(self):
        for k in (
            {"dat": False}, {"dat": "true"}, {"dat": 1}, {"ngay": None}, {"ngay": "02/01/2027"}, {"ngay": "2027-01-03"},
            {"bang_chung": None}, {"bang_chung": "  "}, {"bang_chung": "x"}, {"bang_chung": "docs/khong-co.md"}, {"bang_chung": "docs/"},
            {"bang_chung": "README.md"}, {"bang_chung": "docs/../README.md"}, {"bang_chung": "/etc/passwd"},
        ):
            with self.subTest(k):
                self.assertEqual(len(self.doi(**k)), 1)

    def test_thieu_lap_hoac_sai_khuon_la_chan(self):
        thieu = {"v": 1, "dieu_kien": DU["dieu_kien"][1:]}
        lap = {"v": 1, "dieu_kien": [DU["dieu_kien"][1], *DU["dieu_kien"][1:]]}
        for d in (thieu, lap, {}, [], None, {"v": 2, "dieu_kien": DU["dieu_kien"]}, {"v": 1, "dieu_kien": ["x"]}):
            with self.subTest(d):
                self.assertTrue(kd.kiem(d, NAY))

    def test_tep_that_dung_khuon(self):
        that = json.loads(kd.TEP.read_text(encoding="utf-8"))
        self.assertEqual(sorted(m["ma"] for m in that["dieu_kien"]), sorted(kd.BAT_BUOC))

    def test_release_chi_nhan_the_tren_main(self):
        s = (HERE.parents[1] / ".github" / "workflows" / "release.yml").read_text(encoding="utf-8")
        dau = s.split("\njobs:\n", 1)[1].split("\n  cong-ci:", 1)[0]
        self.assertEqual(dau.count("fetch-depth: 0"), 1)
        buoc = [b for b in re.split(r"(?m)^      - ", dau) if "merge-base" in b]
        self.assertEqual(len(buoc), 1)
        self.assertRegex(buoc[0], r"(?m)^        run: git merge-base --is-ancestor HEAD refs/remotes/origin/main \|\| \{ .*exit 1; \}$")
        self.assertNotRegex(buoc[0], r"(?m)^        (if|shell|env)\s*:")

    def test_release_goi_cong_o_job_dau_va_moi_job_cho_job_do(self):
        s = (HERE.parents[1] / ".github" / "workflows" / "release.yml").read_text(encoding="utf-8")
        jobs = re.split(r"(?m)^  (?=[^\s#])", s.split("\njobs:\n", 1)[1])
        jobs = {j.split(":", 1)[0]: j for j in jobs if j.strip()}
        buoc = [b for b in re.split(r"(?m)^      - ", jobs["version"]) if "kiem_dieu_kien.py" in b]
        self.assertEqual(len(buoc), 1)
        # Bước cổng chỉ có tên và lệnh: thêm `if`, `shell`, `env`... đều có thể làm nó báo đạt mà không kiểm.
        dong = [d.strip() for d in buoc[0].splitlines() if d.strip() and not d.strip().startswith("#")]
        self.assertEqual(len(dong), 2, dong)
        self.assertTrue(dong[0].startswith("name: "), dong)
        self.assertEqual(dong[1], "run: python3 -I packaging/tools/kiem_dieu_kien.py")
        self.assertNotRegex(jobs["version"], KHOA_IF_JOB)
        self.assertNotIn("continue-on-error", s)
        # `defaults.run.shell` (cả workflow hoặc job) đổi trình chạy của mọi bước.
        self.assertNotRegex(s, r"""(?m)^\s*["']?defaults["']?\s*:""")
        self.assertGreater(len(jobs), 3)
        for ten, j in jobs.items():
            if ten != "version":
                self.assertRegex(j, r"(?m)^    needs:[^#\n]*\bversion\b", ten)
                # `if:` cấp job có thể cho job chạy dù job `version` đỏ; cấp bước (dọn khoá tạm) thì không sao.
                self.assertNotRegex(j, KHOA_IF_JOB, ten)


if __name__ == "__main__":
    unittest.main()
