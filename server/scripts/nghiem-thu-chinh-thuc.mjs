// CHỦ DỰ ÁN chạy trên máy của mình: nghiệm thu máy chủ chính thức bằng "Đơn vị thử nghiệm" (runbook API-HA-TANG mục 3a). Chỉ dữ liệu giả.
// Máy chủ chính thức không có đường /thu/, nên kịch bản đi đúng đường của app: mã kích hoạt lấy ở trang quản trị, khoá P-256, phiên, lệnh, tệp.
//   node scripts/nghiem-thu-chinh-thuc.mjs --buoc truoc    hỏi 3 mã (văn thư, lãnh đạo, công chức), tạo văn bản và tệp, thử quyền
//   node scripts/nghiem-thu-chinh-thuc.mjs --buoc sau      hỏi 1 mã (văn thư) sau khi khôi phục có chuyển: dữ liệu và tệp còn đúng
//   node scripts/nghiem-thu-chinh-thuc.mjs --buoc danh-thuc hỏi 1 mã (lãnh đạo), đôn đốc công chức giả đang dùng app Android: thử FCM (mục 2b)
//   node scripts/nghiem-thu-chinh-thuc.mjs --chi-do     chỉ đo đường gửi lên, không hỏi mã, không ghi gì
// Mã gõ vào không hiện ra và không được ghi lại. Khoá thiết bị giả chỉ ở bộ nhớ. Dừng ngay nếu tên đơn vị không có chữ "thử".
import { createHash, randomBytes, webcrypto } from 'node:crypto';
import { lookup } from 'node:dns';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { request } from 'node:https';
import { setDefaultAutoSelectFamilyAttemptTimeout } from 'node:net';
import { homedir } from 'node:os';
import path from 'node:path';
import { createInterface } from 'node:readline';
import { parseArgs } from 'node:util';
import { clearTimeout, setTimeout } from 'node:timers';

const { values: a } = parseArgs({ options: { buoc: { type: 'string' }, 'cuc-bo': { type: 'string' }, 'chi-do': { type: 'boolean' } } });
const dung = (m) => {
  console.error(`LỖI: ${m}`);
  process.exit(2);
};
if (a['chi-do'] !== true && !['truoc', 'sau', 'danh-thuc'].includes(a.buoc)) dung('cần --buoc truoc, --buoc sau hoặc --buoc danh-thuc');
if (a['cuc-bo'] !== undefined && !/^\d{4,5}$/.test(a['cuc-bo'])) dung('--cuc-bo là số cổng của chay-cuc-bo.sh');
const cucBo = a['cuc-bo'] !== undefined;
const GOC = cucBo ? `http://127.0.0.1:${a['cuc-bo']}` : 'https://api-tmylink.tsumind.com';
// Tên miền nằm trong chuỗi ký của phiên; máy chủ cục bộ chạy cấu hình staging.
const TEN_MIEN = cucBo ? 'api-thu-tmylink.tsumind.com' : 'api-tmylink.tsumind.com';
const THU_MUC = path.join(homedir(), '.local/state/tsumind');
const TEP_NHO = path.join(THU_MUC, cucBo ? 'tsutmylink-nghiem-thu-cuc-bo.json' : 'tsutmylink-nghiem-thu.json');
setDefaultAutoSelectFamilyAttemptTimeout(5000);

let soLoi = 0;
function kiem(dk, moTa) {
  console.log(`${dk ? 'ĐẠT  ' : 'TRƯỢT'} ${moTa}`);
  if (!dk) soLoi++;
}

function uuid7() {
  const b = randomBytes(16);
  b.writeUIntBE(Date.now(), 0, 6);
  b[6] = 0x70 | (b[6] & 0x0f);
  b[8] = 0x80 | (b[8] & 0x3f);
  const h = b.toString('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
}
const sha = (x) => createHash('sha256').update(x).digest('hex');
const b64u = (x) => Buffer.from(x).toString('base64url');

// Hỏi mà không hiện chữ gõ vào. Không phải cửa sổ lệnh (thử tự động) thì đọc từng dòng.
const rl = createInterface({ input: process.stdin, output: process.stdout, terminal: process.stdin.isTTY === true });
if (process.stdin.isTTY) rl._writeToOutput = () => undefined;
const dong = rl[Symbol.asyncIterator]();
async function hoiMa(ai) {
  process.stdout.write(`Mã kích hoạt của ${ai} (không hiện khi gõ), rồi Enter: `);
  const r = await dong.next();
  process.stdout.write('\n');
  const ma = r.done ? '' : r.value.trim();
  if (ma === '') dung('không có mã');
  return ma;
}

async function gui(duong, than, phien) {
  const r = await fetch(`${GOC}${duong}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', ...(phien ? { authorization: `Bearer ${phien}` } : {}) },
    body: JSON.stringify(than),
  });
  return { status: r.status, j: await r.json() };
}

// Đo tốc độ gửi lên bằng trang đo của Cloudflare nhưng đi qua đúng địa chỉ của máy chủ API: có nhà mạng bóp riêng dải địa chỉ này (30/12/2026: IPv4 10-100 KB/s,
// IPv6 gần 2 MB/s). Máy chủ chỉ nhận một tệp trong 5 phút, tệp 30 MiB cần hơn 105 KB/s ⇒ đo TRƯỚC khi hỏi mã, kẻo mã bị dùng rồi mới hỏng.
const TOC_DO_CAN = 150;
function doGuiLen() {
  const than = randomBytes(3_000_000);
  return new Promise((xong) => {
    let diaChi = '?';
    let dau = Date.now();
    const kq = (kbs) => xong({ kbs, diaChi });
    const rq = request(
      {
        host: 'speed.cloudflare.com',
        path: '/__up',
        method: 'POST',
        agent: false,
        headers: { 'content-length': than.length },
        lookup: (_ten, tuyChon, cb) => lookup(TEN_MIEN, tuyChon, cb),
      },
      (p) => {
        p.resume();
        p.on('end', () => kq(p.statusCode === 200 ? than.length / (Date.now() - dau) : null));
      },
    );
    // Quá hạn là dưới mức cần (3 MB trong 20 giây = 150 KB/s).
    const hen = setTimeout(() => {
      kq(0);
      rq.destroy();
    }, than.length / TOC_DO_CAN + 5000);
    rq.on('socket', (o) => o.on('secureConnect', () => {
      diaChi = o.remoteAddress;
      dau = Date.now();
    }));
    rq.on('error', () => kq(null));
    rq.on('close', () => clearTimeout(hen));
    rq.end(than);
  });
}
async function kiemDuongGui() {
  const { kbs, diaChi } = await doGuiLen();
  const loai = diaChi.includes(':') ? 'IPv6' : 'IPv4';
  if (kbs === null) dung('không đo được đường gửi lên. Chưa hỏi mã nào; kiểm mạng rồi chạy lại');
  if (kbs < TOC_DO_CAN) dung(`đường gửi lên tới máy chủ (${loai}) dưới ${TOC_DO_CAN} KB/s, tệp 30 MiB sẽ quá hạn. Chưa hỏi mã nào. Chạy bằng Node của Windows (có IPv6) hoặc đổi mạng, xem runbook 3a`);
  console.log(`ĐẠT   đường gửi lên (${loai}): ${String(Math.round(kbs))} KB/s`);
}

const loiCua = (r) => [r.j.loi ?? r.status, r.j.chi_tiet].filter(Boolean).join(' - ');
async function vaoMay(ai, vaiTro, ma) {
  const khoa = await webcrypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign', 'verify']);
  const spki = b64u(await webcrypto.subtle.exportKey('spki', khoa.publicKey));
  const kh = await gui('/v1/thiet-bi/kich-hoat', { v: 1, ma, khoa_cong_khai: spki, ten_thiet_bi: 'Máy nghiệm thu', nen_tang: 'windows' });
  if (kh.status !== 201) dung(`kích hoạt ${ai} bị từ chối: ${loiCua(kh)}`);
  if (!/thử/i.test(kh.j.don_vi.ten.normalize('NFC'))) dung('mã này thuộc đơn vị không có chữ "thử" trong tên: đã dừng. Mã đã bị dùng và đơn vị đó có thêm "Máy nghiệm thu": thu hồi máy này ở trang quản trị rồi cấp mã mới');
  if (kh.j.tai_khoan.vai_tro !== vaiTro) dung(`tài khoản này có vai trò ${kh.j.tai_khoan.vai_tro}, cần ${vaiTro}`);
  const dungLai = await gui('/v1/thiet-bi/kich-hoat', { v: 1, ma, khoa_cong_khai: spki, ten_thiet_bi: 'x', nen_tang: 'windows' });
  kiem(dungLai.status === 401, `${ai}: kích hoạt được, mã dùng lại bị từ chối`);
  const id = kh.j.thiet_bi;
  const m = { id, khoa: khoa.privateKey, ai, phien: '', tk: kh.j.tai_khoan, dv: kh.j.don_vi.id };
  await dangNhap(m);
  return m;
}
// Phiên chỉ sống 10 phút: gọi lại trước việc dài.
async function dangNhap(m) {
  const tt = (await gui('/v1/phien/thach-thuc', { v: 1, thiet_bi: m.id })).j.thach_thuc;
  const ky = await webcrypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, m.khoa, new TextEncoder().encode(`tmylink-phien-v1\n${m.id}\n${tt}\n${TEN_MIEN}`));
  const p = await gui('/v1/phien', { v: 1, thiet_bi: m.id, thach_thuc: tt, chu_ky: b64u(ky) });
  if (p.status !== 200) dung(`đăng nhập ${m.ai} bị từ chối: ${loiCua(p)}`);
  m.phien = p.j.phien;
}

const lenh = async (m, l) => {
  const r = await gui('/v1/lenh', { v: 1, lenh: [{ khoa: uuid7(), du_lieu: {}, ...l }] }, m.phien);
  return r.j.ket_qua?.[0] ?? { ma_loi: r.j.loi };
};
const guiTep = async (m, id, vanBan, than) => {
  const r = await fetch(`${GOC}/v1/tep/${id}`, {
    method: 'PUT',
    headers: { authorization: `Bearer ${m.phien}`, 'x-van-ban': vanBan, 'x-ten-tep': encodeURIComponent('nghiệm thu.pdf'), 'x-sha256': sha(than) },
    body: than,
  });
  return r.status;
};
// Mạng đứt giữa chừng hoặc máy chủ báo quá chậm (429) thì gửi lại, tối đa 3 lần. Lần trước đã tới nơi mà mất câu trả lời thì máy chủ trả 200 "trung".
const guiTepLon = async (m, id, vanBan, than) => {
  for (let lan = 1; ; lan++) {
    await dangNhap(m);
    let kq;
    try {
      kq = await guiTep(m, id, vanBan, than);
    } catch (e) {
      kq = e.cause?.code ?? e.name;
    }
    if (kq === 201 || (lan > 1 && kq === 200)) return true;
    console.log(`      gửi lần ${String(lan)} không xong (${String(kq)})`);
    if (lan === 3 || (typeof kq === 'number' && kq !== 429 && kq < 500)) return false;
    await new Promise((x) => setTimeout(x, 5000));
  }
};
const taiTep = async (m, id) => {
  const r = await fetch(`${GOC}/v1/tep/${id}`, { headers: { authorization: `Bearer ${m.phien}` } });
  return { status: r.status, bam: sha(Buffer.from(await r.arrayBuffer())) };
};
async function docBanGhi(m, kieu) {
  const ra = new Map();
  for (let trang = ''; ; ) {
    const r = await fetch(`${GOC}/v1/anh-chup${trang}`, { headers: { authorization: `Bearer ${m.phien}` } });
    if (r.status !== 200) dung(`ảnh chụp trả ${r.status}`);
    const j = await r.json();
    for (const b of j.ban_ghi) if (b.kieu === kieu) ra.set(b.id, b.du_lieu);
    if (j.trang_tiep === null) return ra;
    trang = `?trang=${encodeURIComponent(j.trang_tiep)}`;
  }
}
const docVanBan = (m) => docBanGhi(m, 'van_ban');
const pdf = (co) => {
  const p = Buffer.alloc(co, 0x20);
  p.write('%PDF-1.7\n1 0 obj\n<< /Type /Catalog >>\nendobj\ntrailer\n');
  p.write(randomBytes(32).toString('hex'), 200);
  p.write('\n%%EOF\n', co - 7);
  return p;
};

if (!cucBo && (a['chi-do'] || a.buoc !== 'danh-thuc')) await kiemDuongGui();
if (a['chi-do']) process.exit(0);

const suc = await (await fetch(`${GOC}/v1/suc-khoe`)).json();
kiem(suc.moi_truong === (cucBo ? 'staging' : 'production'), `máy chủ ${suc.moi_truong}`);
kiem((await fetch(`${GOC}/thu/don-vi`, { method: 'POST' })).status === (cucBo ? 401 : 404), cucBo ? 'đường thử đòi khoá' : 'máy chủ chính thức không có đường thử');

if (a.buoc === 'truoc') {
  // Hỏi đủ mã trước: phiên chỉ sống 10 phút.
  const [maVt, maLd, maCc] = [await hoiMa('văn thư'), await hoiMa('lãnh đạo'), await hoiMa('công chức')];
  const vt = await vaoMay('văn thư', 'van_thu', maVt);
  const ld = await vaoMay('lãnh đạo', 'lanh_dao', maLd);
  const cc = await vaoMay('công chức', 'cong_chuc', maCc);
  if (vt.dv !== ld.dv || vt.dv !== cc.dv) dung('ba mã không cùng một đơn vị');
  if (!cc.tk.bo_phan) dung('tài khoản công chức phải thuộc một bộ phận');

  const vb = uuid7();
  const chu = `Văn bản giả nghiệm thu ${new Date().toISOString().slice(0, 16)}`;
  kiem((await lenh(cc, { loai: 'tao_van_ban', id: uuid7(), du_lieu: { chieu: 'den', trich_yeu: 'x' } })).ma_loi === 'khong_du_quyen', 'công chức không tạo được văn bản');
  const t = await lenh(vt, { loai: 'tao_van_ban', id: vb, du_lieu: { chieu: 'den', so_ky_hieu: '1/THU', trich_yeu: chu, do_khan: 0 } });
  kiem(t.ket_qua === 'ap', 'văn thư tạo văn bản');
  kiem(!(await docVanBan(cc)).has(vb), 'công chức chưa được giao thì không thấy');
  const giao = await lenh(ld, { loai: 'giao_viec', id: vb, base_version: t.ban_ghi?.version, du_lieu: { bo_phan_chu_tri: cc.tk.bo_phan, nguoi_chu_tri: cc.tk.id, han_xu_ly: '2099-01-01' } });
  kiem(giao.ket_qua === 'ap', `lãnh đạo giao việc${giao.ma_loi ? ` (${giao.ma_loi})` : ''}`);
  kiem((await docVanBan(cc)).get(vb)?.trich_yeu === chu, 'công chức được giao thì thấy');

  const nho = pdf(100_000);
  const lon = pdf(30 * 1024 * 1024);
  const tep = { nho: { id: uuid7(), bam: sha(nho) }, lon: { id: uuid7(), bam: sha(lon) } };
  kiem((await guiTep(cc, tep.nho.id, vb, nho)) === 201, 'gửi tệp 100 KB');
  let luc = Date.now();
  console.log('      đang gửi tệp 30 MiB, có thể mất vài phút...');
  kiem(await guiTepLon(cc, tep.lon.id, vb, lon), `gửi tệp 30 MiB, ${String(Date.now() - luc)} ms`);
  await dangNhap(vt);
  await dangNhap(ld);
  kiem((await taiTep(vt, tep.nho.id)).bam === tep.nho.bam, 'văn thư tải tệp nhỏ, đúng từng byte');
  luc = Date.now();
  kiem((await taiTep(ld, tep.lon.id)).bam === tep.lon.bam, `lãnh đạo tải tệp 30 MiB, đúng từng byte, ${String(Date.now() - luc)} ms`);

  const version = (await docVanBan(vt)).get(vb)?.version;
  if (!Number.isInteger(version)) dung('không đọc được version của văn bản');
  mkdirSync(THU_MUC, { recursive: true, mode: 0o700 });
  writeFileSync(TEP_NHO, `${JSON.stringify({ don_vi: vt.dv, van_ban: vb, trich_yeu: chu, version, tep })}\n`, { mode: 0o600 });
  console.log(`\nĐơn vị: ${vt.dv}\nĐã ghi mốc so sánh vào ${TEP_NHO}`);
} else if (a.buoc === 'danh-thuc') {
  // Máy Android của công chức giả phải kích hoạt trước và đã cho phép thông báo. Mỗi lượt một văn bản mới: cùng văn bản chỉ đôn đốc được một lần trong 60 phút.
  const ld = await vaoMay('lãnh đạo', 'lanh_dao', await hoiMa('lãnh đạo'));
  const cc = [...(await docBanGhi(ld, 'tai_khoan'))].filter(([, t]) => t.vai_tro === 'cong_chuc' && t.bo_phan);
  if (cc.length !== 1) dung(`cần đúng một công chức có bộ phận, đang có ${String(cc.length)}`);
  const [idCc, tkCc] = cc[0];
  // `toi_luc` chỉ cho biết app đã nhận, không cho biết nhờ đường nào: app còn mở hoặc lượt nền 15 phút rơi đúng lúc cũng ra kết quả này.
  // Vì vậy phải đủ 3 lượt nhận được, mỗi lượt đôn đốc sau ít nhất 2 phút đóng app.
  const CAN = 3;
  let nhan = 0;
  for (let lan = 1; nhan < CAN; lan++) {
    await dangNhap(ld);
    const vb = uuid7();
    const t = await lenh(ld, { loai: 'tao_van_ban', id: vb, du_lieu: { chieu: 'den', so_ky_hieu: `${String(lan)}/THU-FCM`, trich_yeu: 'Văn bản giả thử đánh thức', do_khan: 0 } });
    kiem(t.ket_qua === 'ap', `lượt ${String(lan)}: tạo văn bản${t.ma_loi ? ` (${t.ma_loi})` : ''}`);
    const g = await lenh(ld, { loai: 'giao_viec', id: vb, base_version: t.ban_ghi?.version, du_lieu: { bo_phan_chu_tri: tkCc.bo_phan, nguoi_chu_tri: idCc, han_xu_ly: '2099-01-01' } });
    kiem(g.ket_qua === 'ap', `lượt ${String(lan)}: giao việc${g.ma_loi ? ` (${g.ma_loi})` : ''}`);
    if (g.ket_qua !== 'ap') break;
    process.stdout.write('Mở app một lần cho việc mới hiện ra, đóng app rồi Enter; công cụ tự chờ 2 phút trước khi đôn đốc (gõ x rồi Enter để thôi): ');
    const r = await dong.next();
    process.stdout.write('\n');
    if (r.done || r.value.trim() !== '') break;
    if (!cucBo) await new Promise((x) => setTimeout(x, 120_000));
    await dangNhap(ld);
    const d = await lenh(ld, { loai: 'don_doc', du_lieu: { van_ban: vb, nguoi_nhan: [idCc], loi_nhan: 'Nhắc giả thử đánh thức' } });
    kiem(d.ket_qua === 'ap', `lượt ${String(lan)}: đôn đốc${d.ma_loi ? ` (${d.ma_loi})` : ''}`);
    const luc = Date.now();
    let toi = null;
    while (toi === null && Date.now() - luc < 60_000) {
      await new Promise((x) => setTimeout(x, 3000));
      if ([...(await docBanGhi(ld, 'don_doc')).values()].some((x) => x.van_ban === vb && x.toi_luc)) toi = Date.now() - luc;
    }
    kiem(toi !== null, `lượt ${String(lan)}: ${toi === null ? 'sau 60 giây app chưa nhận' : `app nhận trong ${String(Math.round(toi / 1000))} giây`}`);
    if (toi !== null) nhan++;
  }
  kiem(nhan >= CAN, `app nhận được ${String(nhan)}/${String(CAN)} lượt cần có`);
} else {
  let nho;
  try {
    nho = JSON.parse(readFileSync(TEP_NHO, 'utf8'));
  } catch {
    dung('chưa có mốc so sánh: chạy --buoc truoc trước');
  }
  const vt = await vaoMay('văn thư', 'van_thu', await hoiMa('văn thư'));
  if (vt.dv !== nho.don_vi) dung('mã thuộc đơn vị khác với lượt trước');
  const vb = (await docVanBan(vt)).get(nho.van_ban);
  // Khôi phục có chuyển nâng version thêm 1.000.000 (BIEN_THE_HE). Không nâng ⇒ vẫn là kho cũ, các mục dưới không chứng minh được gì.
  kiem(vb?.version >= nho.version + 1_000_000, 'đơn vị đang chạy trên bản đã khôi phục (có chuyển)');
  kiem(vb?.trich_yeu === nho.trich_yeu && vb.han_xu_ly === '2099-01-01', 'sau khôi phục: văn bản và việc đã giao còn nguyên');
  for (const [ten, t] of Object.entries(nho.tep)) kiem((await taiTep(vt, t.id)).bam === t.bam, `sau khôi phục: tệp ${ten === 'nho' ? '100 KB' : '30 MiB'} mở được, đúng từng byte`);
  const moi = await lenh(vt, { loai: 'tao_van_ban', id: uuid7(), du_lieu: { chieu: 'den', trich_yeu: 'Văn bản giả sau khôi phục' } });
  kiem(moi.ket_qua === 'ap', 'sau khôi phục: ghi tiếp được');
}
rl.close();
console.log(soLoi === 0 ? `\nBƯỚC ${a.buoc.toUpperCase()}: ĐẠT` : `\nBƯỚC ${a.buoc.toUpperCase()}: ${String(soLoi)} MỤC TRƯỢT`);
process.exit(soLoi === 0 ? 0 : 1);
