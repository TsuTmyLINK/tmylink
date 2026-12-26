// Trạng thái hệ thống mà cấp dưới chia sẻ cho lãnh đạo phụ trách (ADR-0029, dong-bo.md mục 3d). Khuôn thân gửi lên + gộp nhiều máy của một người.
import { LoiApi, type MaLoi } from './phan-hoi';
import { chiCoKhoa, laDoiTuong } from './than';

// Xấu dần: hai máy cùng giờ kiểm mà khác nhau thì lấy trạng thái xấu hơn.
export const TRANG_THAI_HT = ['hoat_dong', 'cham', 'loi'] as const;
export type TrangThaiHt = (typeof TRANG_THAI_HT)[number];

export interface MucHt {
  he_thong: string;
  trang_thai: TrangThaiHt;
  // Lúc kiểm, tròn giờ (mili-giây Unix).
  kiem_luc: number;
}

export const GIO_MS = 3600 * 1000;
export const GIU_TRANG_THAI_MS = 7 * 24 * GIO_MS;
export const TRAN_MUC_HT = 300;
// Mỗi lần gửi ghi 2 dòng SQLite (dong-bo.md mục 3d). App gửi khoảng 4 lần mỗi ngày cộng những lần trạng thái đổi.
export const TRAN_BAO = { ngay: 48, don_vi_ngay: 3000 };

export interface NguoiHt {
  tai_khoan: string;
  muc: MucHt[];
}
export type KetQuaBaoHt = { ok: true } | { ok: false; loi: Extract<MaLoi, 'thu_hoi' | 'tam_ngung' | 'khong_du_quyen' | 'qua_nhieu'>; cho_giay?: number };
export type KetQuaXemHt = { ok: true; nguoi: NguoiHt[] } | { ok: false; loi: 'thu_hoi' | 'tam_ngung' };

// Mã mục danh bạ trên máy: UUIDv8 băm từ khoá của mục (`tmylink-core` `record_id`), giống nhau ở mọi máy. Mục tự thêm mang UUIDv7 nên bị từ chối ở đây;
// mục của gói cấu hình cũng là v8, app lọc theo nguồn trước khi gửi.
const LA_MA_DANH_BA = /^[0-9a-f]{8}-[0-9a-f]{4}-8[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;

export const lamTronGio = (luc: number): number => Math.floor(luc / GIO_MS) * GIO_MS;

// Thân `POST /v1/trang-thai-he-thong`: TOÀN BỘ danh sách của máy này, thay bản cũ; rỗng = xoá.
export function kiemBaoHt(than: Record<string, unknown>): MucHt[] {
  chiCoKhoa(than, ['v', 'muc']);
  const ds = than['muc'];
  if (!Array.isArray(ds)) throw new LoiApi('du_lieu_sai');
  if (ds.length > TRAN_MUC_HT) throw new LoiApi('qua_lon', `Tối đa ${String(TRAN_MUC_HT)} hệ thống.`);
  const daCo = new Set<string>();
  return ds.map((m: unknown): MucHt => {
    if (!laDoiTuong(m)) throw new LoiApi('du_lieu_sai');
    chiCoKhoa(m, ['he_thong', 'trang_thai', 'kiem_luc']);
    const { he_thong, trang_thai, kiem_luc } = m;
    if (typeof he_thong !== 'string' || !LA_MA_DANH_BA.test(he_thong) || daCo.has(he_thong)) throw new LoiApi('du_lieu_sai', 'he_thong sai.');
    daCo.add(he_thong);
    if (!(TRANG_THAI_HT as readonly unknown[]).includes(trang_thai)) throw new LoiApi('du_lieu_sai', 'trang_thai sai.');
    // Chỉ nhận tròn giờ: phút giây cho biết lúc người đó mở máy.
    if (typeof kiem_luc !== 'number' || !Number.isSafeInteger(kiem_luc) || kiem_luc <= 0 || kiem_luc % GIO_MS !== 0) throw new LoiApi('du_lieu_sai', 'kiem_luc phải tròn giờ.');
    return { he_thong, trang_thai: trang_thai as TrangThaiHt, kiem_luc };
  });
}

// Đồng hồ máy chạy nhanh ⇒ coi như vừa kiểm; mục quá hạn giữ ⇒ bỏ.
export function locHan(ds: readonly MucHt[], bay: number): MucHt[] {
  const tran = lamTronGio(bay);
  return ds.map((m) => ({ ...m, kiem_luc: Math.min(m.kiem_luc, tran) })).filter((m) => m.kiem_luc > bay - GIU_TRANG_THAI_MS);
}

// Lần kiểm mới nhất của mỗi hệ thống trong các máy của một người.
export function gopMay(may: readonly (readonly MucHt[])[]): MucHt[] {
  const ra = new Map<string, MucHt>();
  const xau = (m: MucHt): number => TRANG_THAI_HT.indexOf(m.trang_thai);
  for (const m of may.flat()) {
    const cu = ra.get(m.he_thong);
    if (cu === undefined || m.kiem_luc > cu.kiem_luc || (m.kiem_luc === cu.kiem_luc && xau(m) > xau(cu))) ra.set(m.he_thong, m);
  }
  return Array.from(ra.values()).sort((a, b) => (a.he_thong < b.he_thong ? -1 : 1));
}
