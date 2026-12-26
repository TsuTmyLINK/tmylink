// Sinh CẶP khoá ký Danh bạ production, chạy MỘT LẦN (runbook KHOA-KY-DANH-BA.md mục 3). Chủ dự án chạy, hoặc agent khi chủ dự án ủy quyền rõ.
//   tsu-kv --tai-khoan may-agent-ghi chay cloudflare-tsumind-workers -- node scripts/sinh-khoa-production.mjs --nguoi-nhan <tệp .pub của age> --ra <tệp .age>
// - Khoá dự phòng: ống thẳng vào `age`, chỉ có bản mã hoá trên đĩa. Làm TRƯỚC: hỏng ở đây thì máy chủ chưa đổi gì.
// - Khoá đang dùng: ống thẳng vào `wrangler secret put KHOA_KY`, không ghi ra đĩa.
// Chỉ in khoá CÔNG KHAI. Đã có tệp --ra, hoặc cấu hình production đã có khoá công khai ⇒ từ chối (xoay khoá: runbook mục 4).
import { spawnSync } from 'node:child_process';
import { generateKeyPairSync } from 'node:crypto';
import { existsSync, linkSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { parseArgs } from 'node:util';
import { unstable_readConfig as docCauHinh } from 'wrangler';

const dung = (m) => {
  console.error(`LỖI: ${m}`);
  process.exit(2);
};
const { values: a } = parseArgs({ options: { 'nguoi-nhan': { type: 'string' }, ra: { type: 'string' } } });
if (!a['nguoi-nhan'] || !a.ra) dung('thiếu --nguoi-nhan hoặc --ra');
if (existsSync(a.ra)) dung(`đã có ${a.ra}, không ghi đè`);
if (!process.env.CLOUDFLARE_API_TOKEN) dung('thiếu CLOUDFLARE_API_TOKEN (chạy qua tsu-kv)');
if (!/^age1[0-9a-z]{58}$/.test(readFileSync(a['nguoi-nhan'], 'utf8').trim())) dung('--nguoi-nhan không phải khoá công khai age');
const goc = path.resolve(import.meta.dirname, '..');
const cauHinh = path.join(goc, 'ky/wrangler.jsonc');
if (docCauHinh({ config: cauHinh }).vars?.KHOA_CONG_KHAI) dung('production đã có KHOA_CONG_KHAI: dùng quy trình xoay khoá');

// Wrangler che thân yêu cầu trong nhật ký gỡ lỗi; ép bật để biến môi trường của máy không tắt được.
const env = { ...process.env, WRANGLER_LOG_SANITIZE: 'true' };
// Tệp cấu hình có thể cũ hơn máy chủ ⇒ hỏi thẳng máy chủ (chỉ trả TÊN secret).
const l = spawnSync('npx', ['wrangler', 'secret', 'list', '--config', cauHinh, '--format', 'json'], { cwd: goc, env, stdio: ['ignore', 'pipe', 'ignore'] });
let ten;
try {
  ten = JSON.parse(l.stdout.toString()).map((x) => x.name);
} catch {
  dung('không đọc được danh sách secret của Worker ký: Worker chưa deploy, hoặc token thiếu quyền');
}
if (l.status !== 0 || ten.includes('KHOA_KY')) dung('Worker ký production đã có KHOA_KY: dùng quy trình xoay khoá');

function sinh() {
  const { publicKey, privateKey } = generateKeyPairSync('ed25519');
  const spki = publicKey.export({ type: 'spki', format: 'der' });
  return { ck: spki.subarray(spki.length - 32).toString('base64url'), rieng: privateKey.export({ type: 'pkcs8', format: 'der' }).toString('base64') };
}

const dangDung = sinh();
const duPhong = sinh();

const m = spawnSync('age', ['-R', a['nguoi-nhan']], { input: duPhong.rieng, stdio: ['pipe', 'pipe', 'ignore'] });
if (m.status !== 0 || !m.stdout.subarray(0, 21).equals(Buffer.from('age-encryption.org/v1'))) dung('age không mã hoá được khoá dự phòng');
const tam = `${a.ra}.tam`;
writeFileSync(tam, m.stdout, { mode: 0o600, flag: 'wx' });
linkSync(tam, a.ra);
rmSync(tam);

const w = spawnSync('npx', ['wrangler', 'secret', 'put', 'KHOA_KY', '--config', cauHinh], { cwd: goc, env, input: dangDung.rieng, stdio: ['pipe', 'ignore', 'ignore'] });
if (w.status !== 0) {
  rmSync(a.ra);
  dung(`wrangler secret put thoát ${String(w.status)}; đã xoá khoá dự phòng vừa tạo. Mất mạng giữa chừng thì máy chủ có thể đã nhận khoá: xem tên secret rồi mới chạy lại.`);
}
console.log(`ĐẠT. KHOA_CONG_KHAI (đang dùng, dự phòng): ${dangDung.ck},${duPhong.ck}`);
console.log(`Khoá dự phòng đã mã hoá: ${a.ra}. Phải có một bản ngoài máy trước khi phát bản đầu tiên.`);
