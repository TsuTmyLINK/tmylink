// Đánh thức app Android đang đóng qua FCM (TT5 mốc C, ADR-0022 mục 2.6, dong-bo.md mục 5a). Google chỉ nhận mã cài đặt của app và một chuỗi ngẫu nhiên:
// không tên, không nội dung, không mã bản ghi. Mã cài đặt mã hoá khi lưu; mã, khoá tài khoản dịch vụ và access token không bao giờ vào nhật ký.
import { docKek } from './khoa-du-lieu';
import { LoiApi, type MaLoi } from './phan-hoi';
import { chiCoKhoa } from './than';

// Mỗi lượt Alarm gửi tối đa bấy nhiêu máy: gói Free cho 50 subrequest mỗi lượt gọi, còn phải chừa cho access token, D1 và sao lưu cùng lượt.
export const GUI_MOI_LUOT = 35;
// Lỗi tạm (Google quá tải, mất mạng) ⇒ thử lại sau bấy lâu; quá hạn chờ thì bỏ: lượt nền 15 phút của app đã lo.
export const CHO_THU_LAI_MS = 5 * 60 * 1000;
export const HAN_CHO_MS = 3600 * 1000;
// App báo lại cùng một mã ⇒ chỉ ghi khi lần ghi trước đã cũ. App gửi mỗi ngày, nên quá 90 ngày không báo là app không còn ở máy đó.
export const GHI_LAI_MS = 30 * 24 * 3600 * 1000;
export const GIU_MA_MS = 90 * 24 * 3600 * 1000;
// Mỗi máy ghi tối đa bấy nhiêu lần mỗi ngày (UTC): hạn mức ghi của gói Free chia cho mọi đơn vị.
export const TRAN_GHI_NGAY = 10;
// Google nhận song song; Workers cho 6 kết nối ra cùng lúc.
export const GUI_SONG_SONG = 6;
// App ping mỗi 30 giây; im lâu hơn mức này thì kết nối coi như đã chết.
export const WS_IM_MS = 90 * 1000;
const TTL_GIAY = 24 * 3600;
const HAN_GOI_MS = 10_000;

export type KetQuaDanhThuc = { ok: true } | { ok: false; loi: Extract<MaLoi, 'thu_hoi' | 'tam_ngung' | 'khong_du_quyen' | 'qua_nhieu'>; cho_giay?: number };

// Thân `POST /v1/danh-thuc`: mã FCM của chính máy này; `null` = bỏ đăng ký.
export function kiemDanhThuc(than: Record<string, unknown>): string | null {
  chiCoKhoa(than, ['v', 'ma']);
  const ma = than['ma'];
  if (ma === null) return null;
  if (typeof ma !== 'string' || !/^[A-Za-z0-9_:-]{32,1024}$/.test(ma)) throw new LoiApi('du_lieu_sai', 'ma sai.');
  return ma;
}

// ---------- mã hoá khi lưu ----------

export interface MaBoc {
  kek: number;
  boc: string;
}

async function khoaMa(tho: Uint8Array<ArrayBuffer>, donVi: string): Promise<CryptoKey> {
  const goc = await crypto.subtle.importKey('raw', tho, 'HKDF', false, ['deriveKey']);
  const u = new TextEncoder();
  return crypto.subtle.deriveKey(
    { name: 'HKDF', hash: 'SHA-256', salt: u.encode(donVi), info: u.encode('tmylink-danh-thuc-v1') },
    goc,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt'],
  );
}

const thamSo = (iv: Uint8Array<ArrayBuffer>, donVi: string, thietBi: string, kek: number): SubtleCryptoEncryptAlgorithm => ({
  name: 'AES-GCM',
  iv,
  additionalData: new TextEncoder().encode(`tmylink-danh-thuc-v1\n${donVi}\n${thietBi}\n${String(kek)}`),
});

// Thiếu/sai KEK ⇒ `LoiKhoa`.
export async function bocMa(kekTep: string | undefined, donVi: string, thietBi: string, ma: string): Promise<MaBoc> {
  const [kek] = docKek(kekTep);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const kin = new Uint8Array(await crypto.subtle.encrypt(thamSo(iv, donVi, thietBi, kek.so), await khoaMa(kek.tho, donVi), new TextEncoder().encode(ma)));
  return { kek: kek.so, boc: btoa(String.fromCharCode(...iv, ...kin)) };
}

// Thiếu/sai KEK ⇒ `LoiKhoa` (cấu hình hỏng, không phải lỗi của dòng này). `null` ⇒ dòng không bao giờ mở được nữa (KEK cũ đã bỏ, dữ liệu hỏng).
export async function moMa(kekTep: string | undefined, donVi: string, thietBi: string, b: MaBoc): Promise<string | null> {
  const kek = docKek(kekTep).find((k) => k.so === b.kek);
  if (kek === undefined) return null;
  try {
    const tho = Uint8Array.from(atob(b.boc), (c) => c.charCodeAt(0));
    const ro = await crypto.subtle.decrypt(thamSo(tho.slice(0, 12), donVi, thietBi, kek.so), await khoaMa(kek.tho, donVi), tho.slice(12));
    return new TextDecoder().decode(ro);
  } catch {
    return null;
  }
}

// ---------- gửi FCM ----------

interface TaiKhoanFcm {
  du_an: string;
  email: string;
  khoa: Uint8Array<ArrayBuffer>;
}

// Thông điệp lỗi chỉ là mã cố định, không chứa giá trị.
export class LoiFcm extends Error {}

// Secret `FCM_TAI_KHOAN`: JSON tài khoản dịch vụ Google. Chỉ lấy ba trường cần dùng; `token_uri` trong tệp KHÔNG được dùng (địa chỉ ghim trong mã).
function docTaiKhoan(s: string): TaiKhoanFcm {
  try {
    const o = JSON.parse(s) as Record<string, unknown>;
    const { project_id: du_an, client_email: email, private_key: pem } = o;
    if (typeof du_an !== 'string' || !/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(du_an)) throw new Error();
    if (typeof email !== 'string' || !email.endsWith(`@${du_an}.iam.gserviceaccount.com`)) throw new Error();
    const m = typeof pem === 'string' ? /^-----BEGIN PRIVATE KEY-----([A-Za-z0-9+/=\s]+)-----END PRIVATE KEY-----\s*$/.exec(pem) : null;
    if (m?.[1] === undefined) throw new Error();
    return { du_an, email, khoa: Uint8Array.from(atob(m[1].replace(/\s/g, '')), (c) => c.charCodeAt(0)) };
  } catch {
    // Lỗi của JSON.parse trích nguyên văn đầu vào: không để lọt ra ngoài.
    throw new LoiFcm('tai_khoan_sai_khuon');
  }
}

const b64u = (b: Uint8Array): string => btoa(String.fromCharCode(...b)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');

async function xinToken(tk: TaiKhoanFcm, bay: number): Promise<{ token: string; het: number }> {
  const u = new TextEncoder();
  const giay = Math.floor(bay / 1000);
  const dau = b64u(u.encode(JSON.stringify({ alg: 'RS256', typ: 'JWT' })));
  // `scope` là tên quyền dạng URL, không phải nơi kết nối tới (`neutral_hosts` trong network-egress.json).
  const than = b64u(
    u.encode(JSON.stringify({ iss: tk.email, scope: 'https://www.googleapis.com/auth/firebase.messaging', aud: 'https://oauth2.googleapis.com/token', iat: giay, exp: giay + 3600 })),
  );
  let chuKy: ArrayBuffer;
  try {
    const khoa = await crypto.subtle.importKey('pkcs8', tk.khoa, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
    chuKy = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', khoa, u.encode(`${dau}.${than}`));
  } catch {
    throw new LoiFcm('khoa_sai');
  }
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${dau}.${than}.${b64u(new Uint8Array(chuKy))}` }).toString(),
    redirect: 'manual',
    signal: AbortSignal.timeout(HAN_GOI_MS),
  });
  if (r.status !== 200) {
    await r.body?.cancel();
    throw new LoiFcm(`token_${String(r.status)}`);
  }
  const o = await r.json<{ access_token?: unknown; expires_in?: unknown }>();
  if (typeof o.access_token !== 'string' || o.access_token === '' || typeof o.expires_in !== 'number') throw new LoiFcm('token_la');
  // Bỏ sớm 5 phút để không dùng token sắp hết hạn.
  return { token: o.access_token, het: bay + (o.expires_in - 300) * 1000 };
}

// `xong`: Google đã nhận, hoặc từ chối vì lý do gửi lại cũng vậy. `bo_ma`: mã không còn dùng được. `thu_lai`: lỗi tạm.
export type KetQuaGui = 'xong' | 'bo_ma' | 'thu_lai';

// Một bản cho mỗi Durable Object; access token chỉ nằm trong bộ nhớ.
export class MayGuiFcm {
  private dem: { token: string; het: number } | null = null;

  // Có access token dùng được cho cả lượt gửi. Ném `LoiFcm` hoặc lỗi mạng ⇒ chưa gửi gì.
  async chuanBi(taiKhoan: string, bay: number): Promise<(ma: string) => Promise<KetQuaGui>> {
    const tk = docTaiKhoan(taiKhoan);
    if (this.dem === null || this.dem.het <= bay) this.dem = await xinToken(tk, bay);
    const { token } = this.dem;
    return (ma) => this.gui(tk.du_an, token, ma);
  }

  private async gui(duAn: string, token: string, ma: string): Promise<KetQuaGui> {
    let r: Response;
    let loi: string;
    try {
      r = await fetch(`https://fcm.googleapis.com/v1/projects/${duAn}/messages:send`, {
        method: 'POST',
        headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
        body: JSON.stringify({
          message: {
            token: ma,
            data: { t: b64u(crypto.getRandomValues(new Uint8Array(16))) },
            android: { priority: 'HIGH', collapse_key: 'tmylink', ttl: `${String(TTL_GIAY)}s` },
          },
        }),
        redirect: 'manual',
        signal: AbortSignal.timeout(HAN_GOI_MS),
      });
      if (r.status === 200) {
        await r.body?.cancel();
        return 'xong';
      }
      loi = maLoiFcm(await r.json().catch(() => null));
    } catch {
      return 'thu_lai';
    }
    if (loi === 'UNREGISTERED') return 'bo_ma';
    // Mã lỗi của Google là hằng số trong tài liệu, không chứa mã máy.
    console.error(JSON.stringify({ su_kien: 'fcm_loi', trang_thai: r.status, loi }));
    // Mã thuộc dự án Firebase khác. Ghi nhật ký vì có thể do app và máy chủ cấu hình lệch dự án, khi đó mọi máy đều gặp.
    if (loi === 'SENDER_ID_MISMATCH') return 'bo_ma';
    if (r.status === 401) this.dem = null;
    return r.status === 400 ? 'xong' : 'thu_lai';
  }
}

function maLoiFcm(x: unknown): string {
  const ds = (x as { error?: { details?: unknown } } | null)?.error?.details;
  if (!Array.isArray(ds)) return '';
  for (const d of ds as ({ errorCode?: unknown } | null)[]) if (typeof d?.errorCode === 'string' && /^[A-Z_]{1,40}$/.test(d.errorCode)) return d.errorCode;
  return '';
}
