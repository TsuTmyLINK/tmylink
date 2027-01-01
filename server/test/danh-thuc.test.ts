// Đánh thức qua FCM (TT5 mốc C, dong-bo.md mục 5a): ai đăng ký được, mã lưu kín và xoá đúng lúc, gửi gì cho Google, lỗi thì làm gì.
import { listDurableObjectIds, runDurableObjectAlarm, runInDurableObject } from 'cloudflare:test';
import { env } from 'cloudflare:workers';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { CHO_THU_LAI_MS, GHI_LAI_MS, GIU_MA_MS, GUI_MOI_LUOT, HAN_CHO_MS, TRAN_GHI_NGAY, WS_IM_MS, bocMa, moMa } from '../src/danh-thuc';
import type { DonVi } from '../src/don-vi';
import { lenhQuanTri, ngungDonVi } from '../src/quan-tri';
import { stubDonVi } from '../src/sao-luu';
import { moGoi, saoLuuNgay } from './ban-thu';
import { type DonViGia, GOC, chay, denMocSaoLuu, docTho, goi, kichHoat, lenh, phienCua, taoDonViGia, trangThai, uuid7 } from './tien-ich';

const DUONG = '/v1/danh-thuc';
const URL_TOKEN = 'https://oauth2.googleapis.com/token';
const URL_GUI = 'https://fcm.googleapis.com/v1/projects/du-an-gia/messages:send';
const CHU = { loai: 'he_thong', id: 'chu-test' } as const;
const NGAY = 24 * 3600 * 1000;
const maGia = (c = 'a'): string => `may-gia:${c.repeat(140)}`;

type Dong = { thiet_bi: string; kek: number | null; boc: string | null; luc: number; lan: number; cho: number | null; sau: number | null };
const stub = (dv: DonViGia): DurableObjectStub<DonVi> => stubDonVi(env, dv.don_vi);
const trongKho = <T>(dv: DonViGia, f: (o: DonVi, s: SqlStorage) => T): Promise<T> => runInDurableObject(stub(dv), (o: DonVi, st) => f(o, st.storage.sql));
const dong = (dv: DonViGia): Promise<Dong[]> => trongKho(dv, (_o, s) => s.exec<Dong>('SELECT * FROM danh_thuc ORDER BY thiet_bi').toArray());
const lichBao = (dv: DonViGia): Promise<number | null> => runInDurableObject(stub(dv), (_o, st) => st.storage.getAlarm());
const ke = (dv: DonViGia): Promise<string | undefined> =>
  trongKho(dv, (_o, s) => s.exec<{ gia_tri: string }>("SELECT gia_tri FROM _meta WHERE khoa = 'danh_thuc_ke'").toArray()[0]?.gia_tri);
const lam = (dv: DonViGia, l: Record<string, unknown>) => lenhQuanTri(env, CHU, dv.don_vi, l);

async function dangKy(tb: string, ma: unknown, them: Record<string, unknown> = {}): Promise<Response> {
  return goi(DUONG, { v: 1, ma, ...them }, { khoa: await phienCua(tb) });
}
async function dangKyDat(tb: string, ma: string | null): Promise<void> {
  const r = await dangKy(tb, ma);
  expect(r.status, await r.clone().text()).toBe(200);
  expect(await r.json()).toEqual({ v: 1 });
}
async function mayAndroid(dv: DonViGia, tk = dv.tk.cong_chuc_a): Promise<string> {
  return (await kichHoat(dv.don_vi, tk, 'android')).id;
}
async function vanBan(dv: DonViGia): Promise<string> {
  const id = uuid7();
  const du_lieu = { chieu: 'den', so_ky_hieu: '1/THU', ngay_ban_hanh: '2026-12-20', ngay_den: '2026-12-21', co_quan_ban_hanh: 'Cơ quan giả', trich_yeu: 'Trích yếu bí ẩn', do_khan: 0, bo_phan_chu_tri: dv.bp.a, nguoi_chu_tri: dv.tk.cong_chuc_a, han_xu_ly: '2099-01-12' };
  expect(await lenh(dv.tb.chu_tich, { loai: 'tao_van_ban', id, du_lieu })).toMatchObject([{ ket_qua: 'ap' }]);
  return id;
}
async function donDoc(dv: DonViGia, vb: string): Promise<void> {
  expect(await lenh(dv.tb.chu_tich, { loai: 'don_doc', du_lieu: { van_ban: vb, nguoi_nhan: [dv.tk.cong_chuc_a], loi_nhan: 'Lời nhắn bí ẩn' } })).toMatchObject([{ ket_qua: 'ap' }]);
}

// Google giả. `gui` trả lời từng lần gửi; mặc định nhận hết.
interface Goi {
  url: string;
  redirect: string | undefined;
  than: string;
}
let daGoi: Goi[] = [];
let traGui: (ma: string) => Response | Promise<Response> = () => Response.json({ name: 'x' });
let traToken: () => Response = () => Response.json({ access_token: 'token-gia-khong-that', expires_in: 3600 });
const guiDi = (): { token: string; data: Record<string, string>; android: Record<string, string> }[] =>
  daGoi.filter((g) => g.url === URL_GUI).map((g) => (JSON.parse(g.than) as { message: ReturnType<typeof guiDi>[number] }).message);
const loiFcm = (trangThaiHttp: number, errorCode?: string): Response =>
  Response.json({ error: { status: 'X', details: errorCode === undefined ? [] : [{ '@type': 'type.googleapis.com/google.firebase.fcm.v1.FcmError', errorCode }] } }, { status: trangThaiHttp });
let nhatKy: string[] = [];

beforeEach(() => {
  daGoi = [];
  nhatKy = [];
  traGui = () => Response.json({ name: 'x' });
  traToken = () => Response.json({ access_token: 'token-gia-khong-that', expires_in: 3600 });
  vi.spyOn(globalThis, 'fetch').mockImplementation(async (vao, init) => {
    const url = vao instanceof Request ? vao.url : String(vao);
    const than = init?.body instanceof URLSearchParams ? init.body.toString() : typeof init?.body === 'string' ? init.body : '';
    daGoi.push({ url, redirect: init?.redirect, than });
    if (url === URL_TOKEN) return traToken();
    if (url === URL_GUI) return traGui((JSON.parse(than) as { message: { token: string } }).message.token);
    throw new Error(`gọi lạ: ${url}`);
  });
  for (const k of ['error', 'log'] as const) vi.spyOn(console, k).mockImplementation((...x: unknown[]) => void nhatKy.push(x.map(String).join(' ')));
});
afterEach(async () => {
  // Alarm còn treo của đơn vị ở test này không được nổ sang test sau: `daGoi` đếm chung mọi đơn vị.
  for (const id of await listDurableObjectIds(env.DON_VI)) await runInDurableObject(env.DON_VI.get(id), (_o, s) => s.storage.deleteAlarm());
  // Không đường nào được để mã, token, khoá lọt vào nhật ký.
  for (const x of nhatKy) expect(x).not.toMatch(/may-gia|token-gia|PRIVATE KEY|iam\.gserviceaccount/);
  vi.restoreAllMocks();
});

describe('đăng ký mã', () => {
  it('chỉ máy Android có phiên; khuôn chặt; không gửi được qua /v1/lenh', async () => {
    const dv = await taoDonViGia();
    const tb = await mayAndroid(dv);
    expect((await goi(DUONG, { v: 1, ma: maGia() }, { khoa: null })).status).toBe(401);
    expect((await dangKy(dv.tb.cong_chuc_a, maGia())).status).toBe(403);
    for (const ma of [undefined, '', 'ngan', 5, {}, `${maGia()} `, `${maGia()}\n`, 'x'.repeat(1025)]) expect((await dangKy(tb, ma)).status, JSON.stringify(ma)).toBe(400);
    expect((await dangKy(tb, maGia(), { thiet_bi: dv.tb.chu_tich })).status).toBe(400);
    expect(await lenh(tb, { loai: 'dang_ky_danh_thuc', du_lieu: { ma: maGia() } })).toMatchObject([{ ket_qua: 'tu_choi', ma_loi: 'lenh_la' }]);
    expect(await dong(dv)).toEqual([]);
    await dangKyDat(tb, maGia());
    expect(await dong(dv)).toMatchObject([{ thiet_bi: tb, lan: 1, cho: null }]);
  });

  it('mã lưu kín, gắn đơn vị + thiết bị; không vào sao lưu, thay đổi, kiểm toán', async () => {
    const dv = await taoDonViGia();
    const tb = await mayAndroid(dv);
    const truoc = await trangThai(dv.don_vi);
    await dangKyDat(tb, maGia());
    const sau = await trangThai(dv.don_vi);
    // Lần đăng nhập đầu của máy mới có dòng kiểm toán riêng; đăng ký mã thì không.
    expect((await docTho(dv.don_vi, 'nhat-ky')).some((d) => String(d['hanh_dong']).includes('danh_thuc'))).toBe(false);
    expect(sau.seq).toBe(truoc.seq);
    const [d] = await dong(dv);
    if (d === undefined || d.boc === null || d.kek === null) throw new Error('thiếu dòng');
    const b = { kek: d.kek, boc: d.boc };
    expect(atob(b.boc)).not.toContain('may-gia');
    expect(await moMa(env.KEK_TEP, dv.don_vi, tb, b)).toBe(maGia());
    expect(await moMa(env.KEK_TEP, dv.don_vi, dv.tb.chu_tich, b)).toBeNull();
    expect(await moMa(env.KEK_TEP, uuid7(), tb, b)).toBeNull();
    expect(await moMa(`2:${btoa('test-kek-gia-khong-phai-bi-mat00')}`, dv.don_vi, tb, b)).toBeNull();
    await expect(bocMa(undefined, dv.don_vi, tb, maGia())).rejects.toThrow('thieu_kek');
    const goiSl = JSON.stringify(await moGoi((await saoLuuNgay(dv.don_vi)).gz));
    expect(goiSl).not.toContain(b.boc);
  });

  it('mã cũ báo lại thì không ghi; mã mới thay; bản ghi cũ hơn 30 ngày được ghi lại; `null` bỏ; trần mỗi ngày', async () => {
    const dv = await taoDonViGia();
    const tb = await mayAndroid(dv);
    await dangKyDat(tb, maGia());
    const [d1] = await dong(dv);
    await dangKyDat(tb, maGia());
    expect(await dong(dv)).toEqual([d1]);
    await trongKho(dv, (_o, s) => s.exec('UPDATE danh_thuc SET luc = ?', Date.now() - GHI_LAI_MS - 1));
    await dangKyDat(tb, maGia());
    const [d2] = await dong(dv);
    expect(d2?.luc).toBeGreaterThan(Date.now() - 60_000);
    expect(d2?.lan).toBe(1);
    await dangKyDat(tb, null);
    expect(await dong(dv)).toMatchObject([{ boc: null, lan: 1 }]);
    for (let i = 1; i < TRAN_GHI_NGAY; i++) await dangKyDat(tb, maGia(String(i % 10)));
    const r = await dangKy(tb, maGia('z'));
    expect(r.status).toBe(429);
    expect(r.headers.get('retry-after')).toBe('3600');
    // Bỏ thì luôn được, nhưng không trả lại lượt ghi.
    await dangKyDat(tb, null);
    expect((await dangKy(tb, maGia('z'))).status).toBe(429);
  });

  it('máy chủ chưa có tài khoản dịch vụ: nhận lời gọi mà không giữ mã', async () => {
    const dv = await taoDonViGia();
    const tb = await mayAndroid(dv);
    const kq = await runInDurableObject(stub(dv), async (o: DonVi) => {
      const t = o as unknown as { env: Record<string, unknown> };
      const goc = t.env;
      t.env = { ...goc, FCM_TAI_KHOAN: undefined };
      try {
        return await o.dangKyDanhThuc(tb, maGia());
      } finally {
        t.env = goc;
      }
    });
    expect(kq).toEqual({ ok: true });
    expect(await dong(dv)).toEqual([]);
  });

  it('thu hồi máy, khoá tài khoản, ngừng đơn vị ⇒ xoá ngay; thu hồi giữa lúc đang đăng ký không để lại mã', async () => {
    const dv = await taoDonViGia();
    const a = await mayAndroid(dv);
    const b = await mayAndroid(dv, dv.tk.truong_a);
    const c = await mayAndroid(dv, dv.tk.van_thu);
    for (const t of [a, b, c]) await dangKyDat(t, maGia());
    await lam(dv, { loai: 'thu_hoi_thiet_bi', id: a });
    expect((await dong(dv)).map((d) => d.thiet_bi).sort()).toEqual([b, c].sort());
    await lam(dv, { loai: 'khoa_tai_khoan', id: dv.tk.truong_a, khoa: true });
    expect((await dong(dv)).map((d) => d.thiet_bi)).toEqual([c]);
    await runInDurableObject(stub(dv), async (o: DonVi, st) => {
      const cho = o.dangKyDanhThuc(c, maGia('m'));
      st.storage.sql.exec("UPDATE thiet_bi SET trang_thai = 'thu_hoi' WHERE id = ?", c);
      st.storage.sql.exec('DELETE FROM danh_thuc');
      expect(await cho).toEqual({ ok: false, loi: 'thu_hoi' });
      st.storage.sql.exec("UPDATE thiet_bi SET trang_thai = 'hoat_dong' WHERE id = ?", c);
    });
    expect(await dong(dv)).toEqual([]);
    await dangKyDat(c, maGia());
    await ngungDonVi(env, CHU, dv.don_vi);
    expect(await dong(dv)).toEqual([]);
  });

  it('bảo trì xoá mã quá 90 ngày không báo lại, dòng rỗng của hôm trước', async () => {
    const dv = await taoDonViGia();
    const tb = await mayAndroid(dv);
    await dangKyDat(tb, maGia());
    const bay = Date.now();
    await runInDurableObject(stub(dv), (o: DonVi) => o.baoTri(bay + GIU_MA_MS - NGAY));
    expect(await dong(dv)).toHaveLength(1);
    await runInDurableObject(stub(dv), (o: DonVi) => o.baoTri(bay + GIU_MA_MS + 1000));
    expect(await dong(dv)).toEqual([]);
    await dangKyDat(tb, maGia());
    await dangKyDat(tb, null);
    await runInDurableObject(stub(dv), (o: DonVi) => o.baoTri(Date.now() + NGAY + 1000));
    expect(await dong(dv)).toEqual([]);
  });
});

describe('gửi', () => {
  it('đôn đốc ⇒ Alarm nổ ngay, Google chỉ nhận mã máy và chuỗi ngẫu nhiên; chỉ máy Android của người nhận', async () => {
    const dv = await taoDonViGia();
    const tb = await mayAndroid(dv);
    const khac = await mayAndroid(dv, dv.tk.truong_a);
    await dangKyDat(tb, maGia());
    await dangKyDat(khac, maGia('k'));
    const vb = await vanBan(dv);
    expect(await ke(dv)).toBeUndefined();
    await donDoc(dv, vb);
    await vi.waitFor(async () => { expect(guiDi().length + ((await lichBao(dv)) ?? Infinity) / Date.now()).toBeLessThan(2.01); });
    await runDurableObjectAlarm(stub(dv));
    await vi.waitFor(async () => { expect(await ke(dv)).toBeUndefined(); });
    const [m, ...them] = guiDi();
    expect(them).toEqual([]);
    expect(m).toEqual({ token: maGia(), data: { t: expect.stringMatching(/^[A-Za-z0-9_-]{22}$/) as string }, android: { priority: 'HIGH', collapse_key: 'tmylink', ttl: '86400s' } });
    expect(new Set(daGoi.map((g) => g.url))).toEqual(new Set([URL_TOKEN, URL_GUI]));
    for (const g of daGoi) expect(g.redirect).toBe('manual');
    const tatCa = JSON.stringify(daGoi);
    for (const x of ['bí ẩn', dv.don_vi, vb, tb, dv.tk.cong_chuc_a]) expect(tatCa).not.toContain(x);
    const jwt = new URLSearchParams(daGoi[0]?.than).get('assertion')?.split('.')[1] ?? '';
    expect(JSON.parse(atob(jwt.replace(/-/g, '+').replace(/_/g, '/')))).toMatchObject({ aud: URL_TOKEN, scope: 'https://www.googleapis.com/auth/firebase.messaging' });
    expect((await dong(dv)).every((d) => d.cho === null && d.boc !== null)).toBe(true);
    // Lịch trở về sao lưu/nhắc.
    expect(await lichBao(dv)).toBeGreaterThan(Date.now());
  });

  // Đặt sẵn máy đang chờ rồi chạy một lượt Alarm; trả về dòng còn lại.
  async function motLuot(dv: DonViGia, cho = Date.now()): Promise<Dong[]> {
    await trongKho(dv, (_o, s) => {
      s.exec('UPDATE danh_thuc SET cho = ?, sau = NULL WHERE boc IS NOT NULL', cho);
      s.exec("INSERT OR REPLACE INTO _meta (khoa, gia_tri) VALUES ('danh_thuc_ke', '1')");
    });
    await runInDurableObject(stub(dv), (o: DonVi) => o.alarm());
    return dong(dv);
  }

  it('nhắc việc theo lịch cũng đánh thức', async () => {
    const dv = await taoDonViGia();
    await dangKyDat(await mayAndroid(dv), maGia());
    await vanBan(dv);
    const luc = Date.UTC(2099, 0, 12, 0, 30);
    await runInDurableObject(stub(dv), async (o: DonVi) => {
      expect(o.chayNhac(luc)).toBeGreaterThan(0);
      await o.alarm();
    });
    expect(guiDi().map((m) => m.token)).toEqual([maGia()]);
  });

  it('lượt nhắc nổ trễ nhiều giờ vẫn đánh thức', async () => {
    const dv = await taoDonViGia();
    await dangKyDat(await mayAndroid(dv), maGia());
    await vanBan(dv);
    await runInDurableObject(stub(dv), async (o: DonVi, st) => {
      const luc = Date.UTC(2020, 0, 13, 0, 30);
      st.storage.sql.exec("UPDATE van_ban SET han_xu_ly = '2020-01-13'");
      expect(o.chayNhac(luc)).toBeGreaterThan(0);
      await o.alarm();
    });
    expect(guiDi().map((m) => m.token)).toEqual([maGia()]);
  });

  it.each([
    ['404 UNREGISTERED', () => loiFcm(404, 'UNREGISTERED'), 'bo'],
    ['403 SENDER_ID_MISMATCH', () => loiFcm(403, 'SENDER_ID_MISMATCH'), 'bo'],
    ['404 không rõ mã lỗi', () => loiFcm(404), 'cho'],
    ['400', () => loiFcm(400, 'INVALID_ARGUMENT'), 'giu'],
    ['401', () => loiFcm(401), 'cho'],
    ['429', () => loiFcm(429, 'QUOTA_EXCEEDED'), 'cho'],
    ['503 thân không phải JSON', () => new Response('<html>', { status: 503 }), 'cho'],
    ['mất mạng', () => Promise.reject(new TypeError('mạng')), 'cho'],
  ])('Google trả %s', async (_ten, tra, kq) => {
    const dv = await taoDonViGia();
    await dangKyDat(await mayAndroid(dv), maGia());
    traGui = tra;
    const [d] = await motLuot(dv);
    expect(guiDi()).toHaveLength(1);
    expect(d?.boc === null).toBe(kq === 'bo');
    expect(d?.cho !== null).toBe(kq === 'cho');
    if (kq === 'cho') {
      const mocKe = Number(await ke(dv));
      expect(mocKe).toBeGreaterThan(Date.now() + CHO_THU_LAI_MS - 30_000);
      expect(await lichBao(dv)).toBeLessThanOrEqual(mocKe);
    } else expect(await ke(dv)).toBeUndefined();
  });

  it('access token dùng lại giữa các lượt, xin lại sau 401; Google từ chối token ⇒ chờ, vẫn sao lưu', async () => {
    const dv = await taoDonViGia();
    await dangKyDat(await mayAndroid(dv), maGia());
    const soToken = (): number => daGoi.filter((g) => g.url === URL_TOKEN).length;
    await motLuot(dv);
    await motLuot(dv);
    expect(soToken()).toBe(1);
    traGui = () => loiFcm(401);
    await motLuot(dv);
    traToken = () => new Response('{"error":"invalid_grant"}', { status: 400 });
    const daGui = guiDi().length;
    await denMocSaoLuu(stub(dv));
    const [d] = await motLuot(dv);
    expect(soToken()).toBe(2);
    expect(guiDi()).toHaveLength(daGui);
    expect(d?.cho).not.toBeNull();
    expect(nhatKy.some((x) => x.includes('token_400'))).toBe(true);
    expect(await env.DB.prepare("SELECT count(*) AS n FROM sao_luu WHERE don_vi = ? AND ket_qua = 'dat'").bind(dv.don_vi).first<{ n: number }>()).toEqual({ n: 1 });
  });

  it('chờ quá một giờ ⇒ bỏ; mã không mở được ⇒ bỏ mã, không gửi', async () => {
    const dv = await taoDonViGia();
    await dangKyDat(await mayAndroid(dv), maGia());
    expect(await motLuot(dv, Date.now() - HAN_CHO_MS - 1000)).toMatchObject([{ cho: null }]);
    expect(daGoi).toEqual([]);
    await trongKho(dv, (_o, s) => s.exec('UPDATE danh_thuc SET kek = 9'));
    expect(await motLuot(dv)).toMatchObject([{ boc: null, cho: null }]);
    expect(guiDi()).toEqual([]);
  });

  it('mã mới báo trong lúc đang gửi mã cũ: mã cũ chết không kéo mã mới theo; nhắc mới trong lúc gửi không mất', async () => {
    const dv = await taoDonViGia();
    const tb = await mayAndroid(dv);
    await dangKyDat(tb, maGia());
    traGui = async () => {
      await dangKyDat(tb, maGia('n'));
      return loiFcm(404, 'UNREGISTERED');
    };
    const [d] = await motLuot(dv);
    expect(d?.boc).not.toBeNull();
    let lan = 0;
    traGui = async () => {
      if (lan++ === 0) await trongKho(dv, (_o, s) => s.exec('UPDATE danh_thuc SET cho = ?', Date.now() + 5));
      return Response.json({});
    };
    expect(await motLuot(dv)).not.toMatchObject([{ cho: null }]);
    expect(Number(await ke(dv))).toBeLessThan(Date.now() + 1000);
  });

  it('nhiều máy: mỗi lượt gửi có trần, phần còn lại ở Alarm kế; Google chết thì dừng sau nhóm đầu', async () => {
    const dv = await taoDonViGia();
    const n = GUI_MOI_LUOT + 5;
    const ds = await Promise.all(Array.from({ length: n }, async (_x, i) => ({ id: uuid7(), ...(await bocMa(env.KEK_TEP, dv.don_vi, 'x', maGia(String(i % 10)))) })));
    // Mã bọc cho thiết bị khác nên phải bọc lại đúng thiết bị.
    const dung = await Promise.all(ds.map(async (d) => ({ id: d.id, ...(await bocMa(env.KEK_TEP, dv.don_vi, d.id, maGia())) })));
    await trongKho(dv, (_o, s) => { for (const d of dung) s.exec('INSERT INTO danh_thuc (thiet_bi, kek, boc, luc, lan) VALUES (?, ?, ?, ?, 1)', d.id, d.kek, d.boc, Date.now()); });
    traGui = () => loiFcm(503);
    await motLuot(dv);
    expect(guiDi()).toHaveLength(6);
    daGoi = [];
    traGui = () => Response.json({});
    expect((await motLuot(dv)).filter((d) => d.cho !== null)).toHaveLength(5);
    expect(guiDi()).toHaveLength(GUI_MOI_LUOT);
    expect(Number(await ke(dv))).toBeLessThanOrEqual(Date.now());
  });

  it('vài máy hỏng không giữ chân máy khác; cả nhóm hỏng thì lượt sau thử máy chưa thử trước', async () => {
    const dv = await taoDonViGia();
    const ds = await Promise.all(Array.from({ length: GUI_MOI_LUOT + 5 }, async (_x, i) => {
      const id = uuid7();
      return { id, i, ...(await bocMa(env.KEK_TEP, dv.don_vi, id, maGia(i < 6 ? 'h' : 'k'))) };
    }));
    const nap = (hong: number): Promise<void> => trongKho(dv, (_o, s) => {
      s.exec('DELETE FROM danh_thuc');
      // `cho` tăng dần: máy hỏng đứng đầu hàng.
      for (const d of ds.filter((x) => x.i >= 6 - hong)) s.exec('INSERT INTO danh_thuc (thiet_bi, kek, boc, luc, lan, cho) VALUES (?, ?, ?, ?, 1, ?)', d.id, d.kek, d.boc, Date.now(), Date.now() - 60_000 + d.i);
      s.exec("INSERT OR REPLACE INTO _meta (khoa, gia_tri) VALUES ('danh_thuc_ke', '1')");
    });
    const luot = (): Promise<void> => runInDurableObject(stub(dv), (o: DonVi) => o.alarm());
    traGui = (ma) => (ma === maGia('h') ? loiFcm(503) : Response.json({}));
    await nap(3);
    await luot();
    expect(Number(await ke(dv))).toBeLessThanOrEqual(Date.now());
    await luot();
    // Còn đúng ba máy hỏng, mỗi máy mới thử một lần, chờ 5 phút.
    expect(guiDi()).toHaveLength(GUI_MOI_LUOT + 2);
    expect((await dong(dv)).filter((d) => d.cho !== null)).toHaveLength(3);
    expect(Number(await ke(dv))).toBeGreaterThan(Date.now() + CHO_THU_LAI_MS - 30_000);
    daGoi = [];
    await nap(6);
    await luot();
    expect(guiDi()).toHaveLength(6);
    expect(Number(await ke(dv))).toBeGreaterThan(Date.now() + CHO_THU_LAI_MS - 30_000);
    await trongKho(dv, (_o, s) => {
      s.exec('UPDATE danh_thuc SET sau = 1 WHERE sau IS NOT NULL');
      s.exec("UPDATE _meta SET gia_tri = '1' WHERE khoa = 'danh_thuc_ke'");
    });
    await luot();
    expect((await dong(dv)).filter((d) => d.cho !== null).length).toBeLessThanOrEqual(6);
    expect(guiDi().filter((m) => m.token === maGia('k'))).toHaveLength(GUI_MOI_LUOT - 1);
  });

  it('một máy lỗi lẻ không lùi mốc của máy đang chờ xét lại', async () => {
    const dv = await taoDonViGia();
    await dangKyDat(await mayAndroid(dv), maGia());
    const cho = await mayAndroid(dv, dv.tk.truong_a);
    await dangKyDat(cho, maGia('k'));
    const sau = Date.now() + WS_IM_MS;
    await trongKho(dv, (_o, s) => {
      s.exec('UPDATE danh_thuc SET cho = ?, sau = CASE WHEN thiet_bi = ? THEN ? END', Date.now(), cho, sau);
      s.exec("INSERT OR REPLACE INTO _meta (khoa, gia_tri) VALUES ('danh_thuc_ke', '1')");
    });
    traGui = () => loiFcm(503);
    await runInDurableObject(stub(dv), (o: DonVi) => o.alarm());
    expect(guiDi()).toHaveLength(1);
    expect(Number(await ke(dv))).toBe(sau);
  });

  it('máy bị thu hồi trong lúc nhóm trước đang gửi thì không gửi nữa', async () => {
    const dv = await taoDonViGia();
    const ds = await Promise.all(Array.from({ length: 7 }, async (_x, i) => { const id = uuid7(); return { id, ...(await bocMa(env.KEK_TEP, dv.don_vi, id, maGia(String(i)))) }; }));
    await trongKho(dv, (_o, s) => { ds.forEach((d, i) => s.exec('INSERT INTO danh_thuc (thiet_bi, kek, boc, luc, lan, cho) VALUES (?, ?, ?, ?, 1, ?)', d.id, d.kek, d.boc, Date.now(), Date.now() - 60_000 + i)); s.exec("INSERT OR REPLACE INTO _meta (khoa, gia_tri) VALUES ('danh_thuc_ke', '1')"); });
    traGui = async () => {
      await trongKho(dv, (_o, s) => s.exec('DELETE FROM danh_thuc WHERE thiet_bi = ?', ds[6]?.id ?? ''));
      return Response.json({});
    };
    await runInDurableObject(stub(dv), (o: DonVi) => o.alarm());
    expect(guiDi().map((m) => m.token).sort()).toEqual([0, 1, 2, 3, 4, 5].map((i) => maGia(String(i))));
  });

  it('đôn đốc tự nổ Alarm, không chờ lịch 02:30/07:30', async () => {
    const dv = await taoDonViGia();
    // Mã riêng: Alarm của đơn vị ở test trước có thể nổ trong lúc này.
    await dangKyDat(await mayAndroid(dv), maGia('R'));
    await donDoc(dv, await vanBan(dv));
    const cuaMay = (): number => guiDi().filter((m) => m.token === maGia('R')).length;
    await vi.waitFor(() => { expect(cuaMay()).toBe(1); }, { timeout: 5000 });
    await vi.waitFor(async () => { expect(await ke(dv)).toBeUndefined(); });
    await new Promise((xong) => setTimeout(xong, 500));
    expect(cuaMay()).toBe(1);
  });

  it('kho niêm phong không nhận mã; kho đã chuyển hoặc bị bỏ thì xoá mã, không gửi', async () => {
    const dv = await taoDonViGia();
    const tb = await mayAndroid(dv);
    await dangKyDat(tb, maGia());
    await trongKho(dv, (_o, s) => s.exec("INSERT OR REPLACE INTO _meta (khoa, gia_tri) VALUES ('niem_phong', ?)", `${String(Date.now())},thu,`));
    expect(await runInDurableObject(stub(dv), (o: DonVi) => o.dangKyDanhThuc(tb, maGia('m')))).toEqual({ ok: false, loi: 'tam_ngung' });
    // Dấu đã chuyển mà mã còn sót (kho chuyển trước khi có V13).
    await trongKho(dv, (_o, s) => s.exec("UPDATE _meta SET gia_tri = ? WHERE khoa = 'niem_phong'", `${String(Date.now())},thu,1`));
    expect(await motLuot(dv)).toEqual([]);
    expect(daGoi).toEqual([]);
    const dv3 = await taoDonViGia();
    await dangKyDat(await mayAndroid(dv3), maGia());
    await trongKho(dv3, (o) => { o.daChuyenDi('thu'); });
    expect(await dong(dv3)).toEqual([]);
    const dv2 = await taoDonViGia();
    await dangKyDat(await mayAndroid(dv2), maGia());
    await trongKho(dv2, (_o, s) => s.exec("INSERT INTO _meta (khoa, gia_tri) VALUES ('thoi_sao_luu', ?)", String(Date.now())));
    expect(await motLuot(dv2)).toEqual([]);
    expect(daGoi).toEqual([]);
  });

  it('đơn vị đã ngừng: mốc đánh thức sót lại không kéo Alarm về ngay', async () => {
    const dv = await taoDonViGia();
    await ngungDonVi(env, CHU, dv.don_vi);
    await runInDurableObject(stub(dv), async (o: DonVi, st) => {
      st.storage.sql.exec("INSERT OR REPLACE INTO _meta (khoa, gia_tri) VALUES ('danh_thuc_ke', '1')");
      await st.storage.deleteAlarm();
      await (o as unknown as { datLich(): Promise<void> }).datLich();
      expect(await st.storage.getAlarm()).toBeGreaterThan(Date.now());
    });
  });

  // Máy Android có mã và một WebSocket đang mở. `gan` sửa dữ liệu gắn của kết nối ở phía máy chủ.
  async function mayDangNoi(dv: DonViGia): Promise<{ tb: string; ws: WebSocket; gan: (x: Record<string, unknown>) => Promise<void> }> {
    const tb = await mayAndroid(dv);
    await dangKyDat(tb, maGia('W'));
    const r = await chay(new Request(`${GOC}/v1/ws?tu=0`, { headers: { upgrade: 'websocket', authorization: `Bearer ${await phienCua(tb)}`, 'cf-connecting-ip': uuid7() } }));
    const ws = r.webSocket;
    if (ws === null) throw new Error('không có WebSocket');
    ws.accept();
    return {
      tb,
      ws,
      gan: (x) => runInDurableObject(stub(dv), (_o, st) => { for (const w of st.getWebSockets(tb)) w.serializeAttachment({ ...(w.deserializeAttachment() as object), ...x }); }),
    };
  }
  const cuaMay = (): number => guiDi().filter((m) => m.token === maGia('W')).length;
  // Cho hết 90 giây chờ mà không đợi thật: lùi cả lúc có nhắc lẫn mốc thử.
  async function hetCho(dv: DonViGia): Promise<Dong[]> {
    await trongKho(dv, (_o, s) => {
      s.exec('UPDATE danh_thuc SET cho = cho - ?, sau = sau - ? WHERE cho IS NOT NULL', WS_IM_MS, WS_IM_MS);
      s.exec("INSERT OR REPLACE INTO _meta (khoa, gia_tri) VALUES ('danh_thuc_ke', '1')");
    });
    await runInDurableObject(stub(dv), (o: DonVi) => o.alarm());
    return dong(dv);
  }

  it('máy đang nối: chờ 90 giây; còn sống thì thôi, im từ lúc có nhắc thì gửi', async () => {
    const dv = await taoDonViGia();
    const { ws, gan } = await mayDangNoi(dv);
    const vb = await vanBan(dv);
    await donDoc(dv, vb);
    const [d] = await dong(dv);
    expect(d?.sau).toBe((d?.cho ?? 0) + WS_IM_MS);
    expect(Number(await ke(dv))).toBe(d?.sau);
    // Kết nối cũ, dấu sống duy nhất là `ping` sau lúc có nhắc.
    await gan({ mo: 1 });
    const pong = new Promise((xong) => { ws.addEventListener('message', (e) => { if (e.data === 'pong') xong(null); }); });
    ws.send('ping');
    await pong;
    expect(await hetCho(dv)).toMatchObject([{ cho: null, sau: null }]);
    expect(cuaMay()).toBe(0);
    // Nhắc mới, từ đó không `ping` nữa.
    await donDoc(dv, await vanBan(dv));
    await trongKho(dv, (_o, s) => {
      s.exec('UPDATE danh_thuc SET cho = ?, sau = 1', Date.now() + 1000);
      s.exec("INSERT OR REPLACE INTO _meta (khoa, gia_tri) VALUES ('danh_thuc_ke', '1')");
    });
    await runInDurableObject(stub(dv), (o: DonVi) => o.alarm());
    expect(cuaMay()).toBe(1);
    ws.close();
  });

  it('máy báo `da_toi` rồi đóng app trong 90 giây: không đánh thức thừa; báo bản ghi cũ thì vẫn đánh thức', async () => {
    const dv = await taoDonViGia();
    const { tb, ws, gan } = await mayDangNoi(dv);
    const bao = async (id: string): Promise<void> => {
      ws.send(JSON.stringify({ v: 1, loai: 'da_toi', id: [id] }));
      const pong = new Promise((xong) => { ws.addEventListener('message', (e) => { if (e.data === 'pong') xong(null); }); });
      ws.send('ping');
      await pong;
    };
    const ma = async (): Promise<string[]> => trongKho(dv, (_o, s) => s.exec<{ id: string }>('SELECT id FROM don_doc ORDER BY id').toArray().map((x) => x.id));
    await donDoc(dv, await vanBan(dv));
    const [cu] = await ma();
    // Đôn đốc sau tới lúc máy mới báo xong cái trước ⇒ còn chờ.
    await new Promise((xong) => setTimeout(xong, 5));
    await donDoc(dv, await vanBan(dv));
    await bao(cu ?? '');
    await vi.waitFor(async () => { expect(await trongKho(dv, (_o, s) => s.exec('SELECT 1 FROM don_doc WHERE toi_luc IS NOT NULL').toArray().length)).toBe(1); });
    expect((await dong(dv))[0]?.cho).not.toBeNull();
    // Mã lạ không bỏ được lượt đánh thức; mã mới nhất thì bỏ, kể cả khi máy khác của cùng người đã báo trước.
    await bao(uuid7());
    expect((await dong(dv))[0]?.cho).not.toBeNull();
    const moi = (await ma())[1] ?? '';
    await trongKho(dv, (_o, s) => { s.exec('UPDATE don_doc SET toi_luc = 1 WHERE id = ?', moi); });
    await bao(moi);
    await vi.waitFor(async () => { expect(await dong(dv)).toMatchObject([{ thiet_bi: tb, cho: null, sau: null }]); });
    await gan({ mo: 1 });
    ws.close();
    await hetCho(dv);
    expect(cuaMay()).toBe(0);
  });

  it('kết nối đã hết phiên vẫn `ping` được không tính là đang nối', async () => {
    const dv = await taoDonViGia();
    const { ws, gan } = await mayDangNoi(dv);
    const vb = await vanBan(dv);
    await gan({ het: Date.now() - 1000 });
    await donDoc(dv, vb);
    await vi.waitFor(() => { expect(cuaMay()).toBe(1); }, { timeout: 5000 });
    ws.close();
  });
});
