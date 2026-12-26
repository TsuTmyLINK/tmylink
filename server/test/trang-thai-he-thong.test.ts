// Trạng thái hệ thống chia sẻ cho lãnh đạo phụ trách (ADR-0029, dong-bo.md mục 3d): ai xem được ai, khuôn gửi lên, xoá đúng lúc, không lọt ra đường khác.
import { runInDurableObject } from 'cloudflare:test';
import { env } from 'cloudflare:workers';
import { describe, expect, it } from 'vitest';
import type { DonVi } from '../src/don-vi';
import { BANG_KHONG_SAO_LUU, BANG_SAO_LUU } from '../src/luoc-do';
import { lenhQuanTri, ngungDonVi } from '../src/quan-tri';
import { stubDonVi } from '../src/sao-luu';
import { type MucHt, TRAN_BAO, gopMay, locHan } from '../src/trang-thai-he-thong';
import { moGoi, saoLuuNgay } from './ban-thu';
import { type DonViGia, docTho, goi, kichHoat, lenh, phienCua, taoDonViGia, trangThai, uuid7 } from './tien-ich';

const DUONG = '/v1/trang-thai-he-thong';
const GIO = 3600 * 1000;
const NGAY = 24 * GIO;
const CHU = { loai: 'he_thong', id: 'chu-test' } as const;
const HT = ['11111111-1111-8111-8111-111111111111', '22222222-2222-8222-9222-222222222222', '33333333-3333-8333-a333-333333333333'] as const;
const gioNay = (): number => Math.floor(Date.now() / GIO) * GIO;
const muc = (he_thong: string, trang_thai = 'hoat_dong', kiem_luc = gioNay()): Record<string, unknown> => ({ he_thong, trang_thai, kiem_luc });

async function bao(tb: string, ds: unknown, them: Record<string, unknown> = {}): Promise<Response> {
  return goi(DUONG, { v: 1, muc: ds, ...them }, { khoa: await phienCua(tb) });
}
async function baoDat(tb: string, ds: unknown): Promise<void> {
  const r = await bao(tb, ds);
  expect(r.status, await r.clone().text()).toBe(200);
}
type Xem = Record<string, MucHt[]>;
async function xem(tb: string): Promise<Xem> {
  const r = await goi(DUONG, undefined, { khoa: await phienCua(tb) });
  expect(r.status).toBe(200);
  const b = await r.json<{ v: number; nguoi: { tai_khoan: string; muc: MucHt[] }[] }>();
  expect(Object.keys(b).sort()).toEqual(['nguoi', 'v']);
  return Object.fromEntries(b.nguoi.map((n) => [n.tai_khoan, n.muc]));
}
const lam = (dv: DonViGia, l: Record<string, unknown>) => lenhQuanTri(env, CHU, dv.don_vi, l);
const trongKho = <T>(dv: DonViGia, f: (o: DonVi, s: SqlStorage) => T): Promise<T> => runInDurableObject(stubDonVi(env, dv.don_vi), (o: DonVi, st) => f(o, st.storage.sql));
const soDong = (dv: DonViGia): Promise<number> => trongKho(dv, (_o, s) => s.exec<{ n: number }>('SELECT count(*) AS n FROM trang_thai_he_thong').one().n);

describe('ai xem được ai', () => {
  it('lãnh đạo thấy cấp dưới trong phạm vi; vai trò khác chỉ thấy bản của mình', async () => {
    const dv = await taoDonViGia();
    const { tk, tb, bp } = dv;
    const cc = uuid7();
    await lam(dv, { loai: 'tao_tai_khoan', id: cc, ho_ten: 'Công chức B', chuc_vu: '', bo_phan: bp.b, vai_tro: 'cong_chuc', phu_trach: [] });
    const tbB = (await kichHoat(dv.don_vi, cc)).id;
    await baoDat(tb.cong_chuc_a, [muc(HT[0], 'loi')]);
    await baoDat(tb.van_thu, [muc(HT[1])]);
    await baoDat(tbB, [muc(HT[2], 'cham')]);

    // Không gán phụ trách: mọi cấp dưới, kể cả người chưa chia sẻ; không có lãnh đạo khác, không có chính mình.
    const ct = await xem(tb.chu_tich);
    expect(Object.keys(ct).sort()).toEqual([tk.cong_chuc_a, tk.van_thu, tk.truong_a, cc].sort());
    expect(ct[tk.cong_chuc_a]).toEqual([{ he_thong: HT[0], trang_thai: 'loi', kiem_luc: gioNay() }]);
    expect(ct[tk.truong_a]).toEqual([]);
    // Phụ trách bộ phận B: không có mặt ai ngoài phạm vi, kể cả dạng rỗng.
    expect(Object.keys(await xem(tb.pho_ct_b))).toEqual([cc]);
    // Trưởng bộ phận không thấy người của mình; công chức chỉ thấy mình.
    expect(await xem(tb.truong_a)).toEqual({});
    expect(Object.keys(await xem(tb.cong_chuc_a))).toEqual([tk.cong_chuc_a]);

    // Chuyển bộ phận: tính lại ngay ở lần đọc kế.
    await lam(dv, { loai: 'sua_tai_khoan', id: cc, thay: { bo_phan: bp.a } });
    expect(await xem(tb.pho_ct_b)).toEqual({});
  });

  it('lãnh đạo không gửi được; không gửi được qua /v1/lenh; chưa có phiên thì 401', async () => {
    const { tb } = await taoDonViGia();
    const r = await bao(tb.chu_tich, [muc(HT[0])]);
    expect(r.status).toBe(403);
    expect(await lenh(tb.cong_chuc_a, { loai: 'bao_trang_thai_he_thong', du_lieu: { muc: [] } })).toMatchObject([{ ket_qua: 'tu_choi', ma_loi: 'lenh_la' }]);
    expect((await goi(DUONG, undefined, { khoa: null })).status).toBe(401);
    expect((await goi(DUONG, { v: 1, muc: [] }, { khoa: null })).status).toBe(401);
  });
});

describe('khuôn gửi lên', () => {
  it('chỉ nhận mã danh bạ, ba trạng thái, giờ tròn; trường lạ bị từ chối', async () => {
    const dv = await taoDonViGia();
    const tb = dv.tb.cong_chuc_a;
    const sai: unknown[] = [
      [muc('https://vanban.example.vn')],
      [muc('vanban-example')],
      [muc(uuid7())],
      [muc(HT[0]), muc(HT[0])],
      [muc(HT[0], 'tat')],
      [muc(HT[0], 'loi', gioNay() + 1)],
      [muc(HT[0], 'loi', 0)],
      [{ ...muc(HT[0]), url: 'x' }],
      [{ ...muc(HT[0]), do_tre: 12 }],
      {},
      [null],
    ];
    for (const s of sai) expect((await bao(tb, s)).status, JSON.stringify(s)).toBe(400);
    expect((await bao(tb, [], { ten: 'x' })).status).toBe(400);
    expect((await bao(tb, Array.from({ length: 301 }, () => muc(HT[0])))).status).toBe(413);
    expect(await soDong(dv)).toBe(0);
  });

  it('gửi sau thay trọn bản trước; rỗng là xoá; nhiều máy lấy lần kiểm mới nhất', async () => {
    const dv = await taoDonViGia();
    const { tb, tk } = dv;
    const cua = async (): Promise<unknown> => (await xem(tb.chu_tich))[tk.cong_chuc_a];
    await baoDat(tb.cong_chuc_a, [muc(HT[0]), muc(HT[1])]);
    await baoDat(tb.cong_chuc_a, [muc(HT[1], 'cham', gioNay() - 2 * GIO)]);
    expect(await cua()).toEqual([{ he_thong: HT[1], trang_thai: 'cham', kiem_luc: gioNay() - 2 * GIO }]);
    const may2 = (await kichHoat(dv.don_vi, tk.cong_chuc_a)).id;
    await baoDat(may2, [muc(HT[1], 'hoat_dong')]);
    expect(await cua()).toEqual([{ he_thong: HT[1], trang_thai: 'hoat_dong', kiem_luc: gioNay() }]);
    // Tắt ở một máy chỉ bỏ dòng của máy đó.
    await baoDat(may2, []);
    expect(await cua()).toMatchObject([{ trang_thai: 'cham' }]);
    await baoDat(tb.cong_chuc_a, []);
    expect(await cua()).toEqual([]);
    expect(await soDong(dv)).toBe(0);
  });

  it('gộp: cùng giờ thì lấy trạng thái xấu hơn; giờ tương lai kéo về giờ này, quá 7 ngày thì bỏ', () => {
    const m = (trang_thai: MucHt['trang_thai'], kiem_luc: number): MucHt => ({ he_thong: 'a', trang_thai, kiem_luc });
    expect(gopMay([[m('loi', GIO)], [m('hoat_dong', GIO)]])).toEqual([m('loi', GIO)]);
    expect(gopMay([[m('hoat_dong', GIO)], [m('loi', GIO)]])).toEqual([m('loi', GIO)]);
    expect(gopMay([[m('loi', GIO)], [m('hoat_dong', 2 * GIO)]])).toEqual([m('hoat_dong', 2 * GIO)]);
    const bay = 1000 * GIO + 5;
    expect(locHan([m('loi', 1100 * GIO)], bay)).toEqual([m('loi', 1000 * GIO)]);
    expect(locHan([m('loi', bay - 5 - 7 * NGAY)], bay)).toEqual([]);
  });
});

describe('lượt ghi và trần', () => {
  it('một lần gửi ghi 2 dòng dù bao nhiêu hệ thống; gửi lại y nguyên không ghi gì; không để lại dấu trong nhật ký', async () => {
    const dv = await taoDonViGia();
    const tb = dv.tb.cong_chuc_a;
    const nhieu = Array.from({ length: 40 }, (_, i) => muc(`00000000-0000-8000-8000-${String(i).padStart(12, '0')}`)) as unknown as MucHt[];
    const truoc = await trangThai(dv.don_vi);
    const dem = (ds: MucHt[]): Promise<number> =>
      trongKho(dv, (o, s) => {
        const goc = s.exec('SELECT total_changes() AS n').one()['n'] as number;
        expect(o.baoTrangThaiHt(tb, ds)).toEqual({ ok: true });
        return (s.exec('SELECT total_changes() AS n').one()['n'] as number) - goc;
      });
    expect(await dem(nhieu)).toBe(2);
    expect(await dem(nhieu)).toBe(0);
    expect(await dem(nhieu.slice(1))).toBe(2);
    expect(await dem([])).toBe(1);
    expect(await dem([])).toBe(0);
    const sau = await trangThai(dv.don_vi);
    expect({ s: sau.seq, t: sau.so_thay_doi, n: sau.so_nhat_ky }).toEqual({ s: truoc.seq, t: truoc.so_thay_doi, n: truoc.so_nhat_ky });
  });

  it('hết lượt trong ngày ⇒ 429, nhưng vẫn xoá được', async () => {
    const dv = await taoDonViGia();
    const ngay = Math.floor(Date.now() / NGAY);
    await baoDat(dv.tb.cong_chuc_a, [muc(HT[0])]);
    const dat = (khoa: string, so: number): Promise<unknown> => trongKho(dv, (_o, s) => s.exec('INSERT OR REPLACE INTO _meta (khoa, gia_tri) VALUES (?, ?)', khoa, `${String(ngay)},${String(so)}`).toArray());
    await dat(`dem_ht:${dv.tb.cong_chuc_a}`, TRAN_BAO.ngay);
    const thu = (tb: string): Promise<unknown> =>
      trongKho(dv, (o) => o.baoTrangThaiHt(tb, [{ he_thong: HT[1], trang_thai: 'loi', kiem_luc: gioNay() }]));
    expect(await thu(dv.tb.cong_chuc_a)).toMatchObject({ ok: false, loi: 'qua_nhieu' });
    expect(await thu(dv.tb.van_thu)).toEqual({ ok: true });
    await dat('dem_ht:khac', TRAN_BAO.don_vi_ngay);
    expect(await thu(dv.tb.truong_a)).toMatchObject({ ok: false, loi: 'qua_nhieu' });
    await baoDat(dv.tb.cong_chuc_a, []);
    expect((await xem(dv.tb.chu_tich))[dv.tk.cong_chuc_a]).toEqual([]);
  });
});

describe('xoá đúng lúc', () => {
  const dung = async (): Promise<DonViGia> => {
    const dv = await taoDonViGia();
    await baoDat(dv.tb.cong_chuc_a, [muc(HT[0])]);
    await baoDat(dv.tb.van_thu, [muc(HT[0])]);
    return dv;
  };

  it('thu hồi thiết bị, khoá tài khoản, lên lãnh đạo: dòng mất khỏi kho ngay, người khác giữ nguyên', async () => {
    for (const l of [
      (d: DonViGia) => ({ loai: 'thu_hoi_thiet_bi', id: d.tb.cong_chuc_a }),
      (d: DonViGia) => ({ loai: 'khoa_tai_khoan', id: d.tk.cong_chuc_a, khoa: true }),
      (d: DonViGia) => ({ loai: 'sua_tai_khoan', id: d.tk.cong_chuc_a, thay: { vai_tro: 'lanh_dao' } }),
    ]) {
      const dv = await dung();
      await lam(dv, l(dv));
      expect(await trongKho(dv, (_o, s) => s.exec('SELECT thiet_bi FROM trang_thai_he_thong').toArray().map((r) => r['thiet_bi']))).toEqual([dv.tb.van_thu]);
    }
  });

  it('khoá rồi mở khoá không làm dữ liệu cũ hiện lại; đổi tên thì giữ', async () => {
    const dv = await dung();
    await lam(dv, { loai: 'sua_tai_khoan', id: dv.tk.cong_chuc_a, thay: { ho_ten: 'Tên mới' } });
    expect((await xem(dv.tb.chu_tich))[dv.tk.cong_chuc_a]).toHaveLength(1);
    await lam(dv, { loai: 'khoa_tai_khoan', id: dv.tk.cong_chuc_a, khoa: true });
    expect(Object.keys(await xem(dv.tb.chu_tich))).not.toContain(dv.tk.cong_chuc_a);
    await lam(dv, { loai: 'khoa_tai_khoan', id: dv.tk.cong_chuc_a, khoa: false });
    expect((await xem(dv.tb.chu_tich))[dv.tk.cong_chuc_a]).toEqual([]);
  });

  it('ngừng đơn vị ⇒ bảng trống', async () => {
    const dv = await dung();
    await ngungDonVi(env, CHU, dv.don_vi);
    expect(await soDong(dv)).toBe(0);
  });

  it('quá 7 ngày: không đọc được nữa kể cả khi chưa tới lượt dọn; bảo trì xoá khỏi kho', async () => {
    const dv = await dung();
    await trongKho(dv, (_o, s) => s.exec('UPDATE trang_thai_he_thong SET luc = ? WHERE thiet_bi = ?', gioNay() - 7 * NGAY, dv.tb.cong_chuc_a).toArray());
    expect((await xem(dv.tb.chu_tich))[dv.tk.cong_chuc_a]).toEqual([]);
    expect(await soDong(dv)).toBe(2);
    // Bộ đếm lượt gửi của ngày cũ cũng bị dọn, của hôm nay thì giữ.
    await trongKho(dv, (_o, s) => s.exec('UPDATE _meta SET gia_tri = ? WHERE khoa = ?', `${String(Math.floor(Date.now() / NGAY) - 1)},5`, `dem_ht:${dv.tb.cong_chuc_a}`).toArray());
    await runInDurableObject(stubDonVi(env, dv.don_vi), (o: DonVi) => o.baoTri(Date.now()));
    expect(await soDong(dv)).toBe(1);
    expect(await trongKho(dv, (_o, s) => s.exec("SELECT khoa FROM _meta WHERE khoa LIKE 'dem_ht:%'").toArray().map((r) => r['khoa']))).toEqual([`dem_ht:${dv.tb.van_thu}`]);
  });
});

describe('không lọt ra đường khác', () => {
  it('ảnh chụp, kéo thay đổi, nhật ký, bản sao lưu không chứa mã hệ thống', async () => {
    const dv = await taoDonViGia();
    await baoDat(dv.tb.cong_chuc_a, [muc(HT[0], 'loi')]);
    for (const tb of Object.values(dv.tb)) {
      for (const p of ['/v1/anh-chup', '/v1/thay-doi?tu=0']) expect(await (await goi(p, undefined, { khoa: await phienCua(tb) })).text()).not.toContain(HT[0]);
    }
    for (const b of ['thay-doi', 'nhat-ky'] as const) expect(JSON.stringify(await docTho(dv.don_vi, b))).not.toContain('trang_thai_he_thong');
    const ban = await moGoi((await saoLuuNgay(dv.don_vi)).gz);
    expect(ban.bang['tai_khoan']?.dong.length).toBe(5);
    expect(JSON.stringify(ban)).not.toContain(HT[0]);
  });

  it('mọi bảng của kho hoặc vào bản sao lưu, hoặc nằm trong danh sách cố ý bỏ', async () => {
    const dv = await taoDonViGia();
    const co = await trongKho(dv, (_o, s) =>
      s
        .exec<{ name: string }>("SELECT name FROM sqlite_master WHERE type = 'table'")
        .toArray()
        .map((r) => r.name)
        .filter((n) => !n.startsWith('_') && !n.startsWith('sqlite_')),
    );
    expect(co.sort()).toEqual([...BANG_SAO_LUU.map(([t]) => t), ...BANG_KHONG_SAO_LUU].sort());
    expect(BANG_SAO_LUU.map(([t]) => t)).not.toContain('trang_thai_he_thong');
  });
});
