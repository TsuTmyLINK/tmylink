import { generateKeyPairSync } from 'node:crypto';
import path from 'node:path';
import { cloudflareTest, readD1Migrations } from '@cloudflare/vitest-plugin';
import { generateX25519Identity, identityToRecipient } from 'age-encryption';
import { defineConfig } from 'vitest/config';

// Test chạy trong runtime Workers thật (workerd qua miniflare) với cấu hình staging: DO SQLite, D1, R2, giới hạn tần suất là bản cục bộ.
// Khoá age của test sinh mới mỗi lần chạy (không có khoá riêng nào trong repo); KHOA_THU là giá trị rõ ràng giả.
export default defineConfig(async () => {
  // Cùng kiểu khoá với production (X25519, `age-keygen`; `khoaCongKhaiHopLe` chỉ nhận kiểu này). `generateIdentity` từ 0.4.0 sinh khoá lai hậu lượng
  // tử, `age` dưới 1.4 không mở được; muốn chuyển thì đổi cả mã, script và công cụ khôi phục cùng lúc.
  // eslint-disable-next-line @typescript-eslint/no-deprecated
  const danhTinh = await generateX25519Identity();
  const nguoiNhan = await identityToRecipient(danhTinh);
  const migrations = await readD1Migrations(path.join(import.meta.dirname, 'migrations'));
  // Tài khoản dịch vụ Google giả: khoá RSA sinh mỗi lần chạy, `token_uri` trỏ chỗ lạ để test chứng minh mã không dùng nó.
  const taiKhoanFcm = JSON.stringify({
    project_id: 'du-an-gia',
    client_email: 'gui-fcm@du-an-gia.iam.gserviceaccount.com',
    private_key: generateKeyPairSync('rsa', { modulusLength: 2048, privateKeyEncoding: { type: 'pkcs8', format: 'pem' }, publicKeyEncoding: { type: 'spki', format: 'pem' } }).privateKey,
    token_uri: 'https://ke-xau.example/token',
  });
  return {
    plugins: [
      cloudflareTest({
        wrangler: { configPath: './wrangler.jsonc', environment: 'staging' },
        miniflare: {
          bindings: {
            KEK_TEP: `1:${btoa('test-kek-gia-khong-phai-bi-mat00')}`,
            FCM_TAI_KHOAN: taiKhoanFcm,
            KHOA_THU: 'test-token-not-real-0123456789abcdef',
            SAO_LUU_NGUOI_NHAN: nguoiNhan,
            TEST_DANH_TINH_AGE: danhTinh,
            TEST_MIGRATIONS: migrations,
            XAM_NHAP: process.env['XAM_NHAP'] ?? '',
          },
        },
      }),
    ],
    test: { include: ['test/**/*.test.ts'], setupFiles: ['./test/chuan-bi.ts'], testTimeout: 30_000 },
  };
});
