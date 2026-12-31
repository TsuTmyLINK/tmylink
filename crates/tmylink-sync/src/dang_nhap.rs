//! Đăng nhập tập trung của hệ UBND (ADR-0031 mục 2.5): OIDC mã uỷ quyền + PKCE S256 cho ứng dụng công khai (RFC 7636, RFC 8252),
//! giữ và làm mới phiên. THREAT_MODEL T75-T78.
//!
//! - [`YeuCau`]: một lượt đăng nhập (`state`, `nonce`, `code_verifier` ngẫu nhiên, chỉ nằm trong RAM) + địa chỉ mở ở trình duyệt.
//! - [`KhachOidc`]: đổi mã, làm mới, thu hồi. Không theo chuyển hướng, chỉ tin kho gốc Mozilla như [`crate::mang`].
//! - [`GiuPhien`]: cấp access token còn hạn cho lớp API. Access token chỉ nằm trong RAM; refresh token qua [`KhoPhien`] (kho bí mật hệ
//!   điều hành). Máy chủ xoay refresh token mỗi lượt và THU HỒI phiên khi token cũ bị dùng lại ⇒ mọi lượt làm mới đi qua một khoá.

use std::collections::HashMap;
use std::fmt;
use std::future::Future;
use std::time::Duration;

use base64::Engine as _;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use sha2::{Digest as _, Sha256};
use tokio::sync::Mutex;
use tokio::time::Instant;
use zeroize::Zeroizing;

use crate::loi::{KetQua, Loi, SaiThongDiep};
use crate::mang::{PhanHoi, doc_phan_hoi, nen_http};

/// Trần thân phản hồi của máy chủ đăng nhập.
const TRAN_THAN_OIDC: usize = 64 * 1024;
/// Làm mới sớm hơn hạn chừng này để token không hết hạn giữa đường.
const DU_PHONG: Duration = Duration::from_mins(1);
/// Trần độ dài địa chỉ quay về nhận từ hệ điều hành (ứng dụng khác gửi vào được).
const TRAN_QUAY_VE: usize = 4096;

/// Chuỗi bí mật: xoá khỏi RAM khi nhả, không in qua `Debug`.
#[derive(Clone, PartialEq, Eq)]
pub struct BiMat(Zeroizing<String>);

impl BiMat {
    /// Bọc một chuỗi bí mật.
    #[must_use]
    pub fn moi(s: String) -> Self {
        Self(Zeroizing::new(s))
    }

    /// Giá trị thật; chỉ dùng ngay lúc gửi hoặc lưu.
    #[must_use]
    pub fn lo(&self) -> &str {
        &self.0
    }
}

impl fmt::Debug for BiMat {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("BiMat(***)")
    }
}

/// Khai báo ứng dụng ở máy chủ đăng nhập. `client_id` và `quay_ve` do hệ UBND cấp.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CauHinhOidc {
    /// Issuer, vd. `https://id.xanuicam.vn/api/oidc` (không `/` cuối).
    pub issuer: String,
    /// Trang uỷ quyền mở ở trình duyệt, vd. `https://id.xanuicam.vn/authorize`.
    pub trang_uy_quyen: String,
    /// Mã ứng dụng đã đăng ký.
    pub client_id: String,
    /// Địa chỉ quay về, khớp tuyệt đối với bản đã đăng ký.
    pub quay_ve: String,
    /// CHỈ cho test với máy chủ local. App không bao giờ bật.
    pub cho_phep_http_cuc_bo: bool,
}

impl CauHinhOidc {
    fn doc_url(&self, s: &str) -> KetQua<reqwest::Url> {
        let u = reqwest::Url::parse(s).map_err(|_| Loi::CauHinh("oidc"))?;
        let cuc_bo = self.cho_phep_http_cuc_bo && u.scheme() == "http" && u.host_str() == Some("127.0.0.1");
        let sach = u.username().is_empty()
            && u.password().is_none()
            && u.query().is_none()
            && u.fragment().is_none();
        if (u.scheme() == "https" || cuc_bo) && sach {
            Ok(u)
        } else {
            Err(Loi::CauHinh("oidc phải là https"))
        }
    }

    fn kiem(&self) -> KetQua<()> {
        self.doc_url(&self.issuer)?;
        self.doc_url(&self.trang_uy_quyen)?;
        let q = reqwest::Url::parse(&self.quay_ve).map_err(|_| Loi::CauHinh("quay_ve"))?;
        // RFC 8252: giao thức riêng dạng tên miền đảo (có dấu chấm), hoặc http tới đúng 127.0.0.1.
        let rieng = q.scheme().contains('.');
        let vong = q.scheme() == "http" && q.host_str() == Some("127.0.0.1");
        if !(rieng || vong) || self.quay_ve.contains(['?', '#']) {
            return Err(Loi::CauHinh("quay_ve"));
        }
        if self.client_id.is_empty() || self.issuer.ends_with('/') {
            return Err(Loi::CauHinh("oidc"));
        }
        Ok(())
    }
}

fn ngau_nhien() -> KetQua<String> {
    let mut b = Zeroizing::new([0u8; 32]);
    getrandom::fill(&mut *b).map_err(|_| Loi::CauHinh("ngẫu nhiên"))?;
    Ok(URL_SAFE_NO_PAD.encode(*b))
}

fn thu_thach(verifier: &str) -> String {
    URL_SAFE_NO_PAD.encode(Sha256::digest(verifier.as_bytes()))
}

/// Một lượt đăng nhập đang chờ trình duyệt quay về. Không ghi xuống đĩa: app bị tắt giữa chừng thì đăng nhập lại từ đầu.
#[derive(Debug)]
pub struct YeuCau {
    dia_chi: String,
    state: BiMat,
    nonce: BiMat,
    verifier: BiMat,
}

/// Mã uỷ quyền đã kiểm `state` và `iss`; đổi được một lần, sống khoảng 30 giây.
#[derive(Debug)]
pub struct MaUyQuyen(BiMat);

impl YeuCau {
    /// Tạo lượt mới với bí mật ngẫu nhiên.
    pub fn moi(ch: &CauHinhOidc) -> KetQua<Self> {
        ch.kiem()?;
        let (state, nonce, verifier) = (ngau_nhien()?, ngau_nhien()?, ngau_nhien()?);
        let mut u = ch.doc_url(&ch.trang_uy_quyen)?;
        u.query_pairs_mut()
            .append_pair("response_type", "code")
            .append_pair("client_id", &ch.client_id)
            .append_pair("redirect_uri", &ch.quay_ve)
            .append_pair("scope", "openid profile offline_access")
            .append_pair("state", &state)
            .append_pair("nonce", &nonce)
            .append_pair("code_challenge", &thu_thach(&verifier))
            .append_pair("code_challenge_method", "S256");
        Ok(Self {
            dia_chi: u.into(),
            state: BiMat::moi(state),
            nonce: BiMat::moi(nonce),
            verifier: BiMat::moi(verifier),
        })
    }

    /// Địa chỉ mở ở trình duyệt hệ thống.
    #[must_use]
    pub fn dia_chi(&self) -> &str {
        &self.dia_chi
    }

    /// Đọc địa chỉ quay về. Ứng dụng khác trên máy cũng gửi được địa chỉ vào đây, nên sai `state` ⇒ [`Loi::DangNhap`]
    /// `khong_khop` và lượt đang chờ vẫn dùng tiếp được.
    pub fn doc_quay_ve(&self, ch: &CauHinhOidc, dia_chi: &str) -> KetQua<MaUyQuyen> {
        let khong_khop = || Loi::DangNhap("khong_khop");
        if dia_chi.len() > TRAN_QUAY_VE {
            return Err(khong_khop());
        }
        let (goc, truy_van) = dia_chi.split_once('?').ok_or_else(khong_khop)?;
        if goc != ch.quay_ve || truy_van.contains('#') {
            return Err(khong_khop());
        }
        let u = reqwest::Url::parse(dia_chi).map_err(|_| khong_khop())?;
        let mut ts: HashMap<String, String> = HashMap::new();
        for (k, v) in u.query_pairs() {
            if ts.insert(k.into_owned(), v.into_owned()).is_some() {
                return Err(khong_khop());
            }
        }
        if ts.get("state").map(String::as_str) != Some(self.state.lo()) {
            return Err(khong_khop());
        }
        // RFC 9207: chặn trộn máy chủ đăng nhập. Bản lỗi có thể không kèm `iss`, nhưng có thì phải đúng.
        let co_iss = match ts.get("iss") {
            Some(i) if *i != ch.issuer => return Err(khong_khop()),
            i => i.is_some(),
        };
        if let Some(e) = ts.get("error") {
            return Err(Loi::DangNhap(if e == "access_denied" {
                "tu_choi"
            } else {
                "may_chu"
            }));
        }
        match ts.remove("code") {
            Some(c) if co_iss && !c.is_empty() => Ok(MaUyQuyen(BiMat::moi(c))),
            _ => Err(khong_khop()),
        }
    }
}

/// Phần của phiên phải sống qua lần tắt app.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PhienLuu {
    /// `sub` của tài khoản: đổi người ⇒ lớp trên phải xoá bản đệm của người trước.
    pub nguoi_dung: String,
    /// Refresh token hiện hành.
    pub lam_moi: BiMat,
}

/// Kho bí mật của hệ điều hành (Android Keystore, Windows DPAPI).
pub trait KhoPhien: Send + Sync {
    /// Phiên đã lưu; `None` khi chưa đăng nhập. Kho lỗi ⇒ `Err`, không được coi là chưa đăng nhập.
    fn doc(&self) -> impl Future<Output = KetQua<Option<PhienLuu>>> + Send;
    /// Ghi đè phiên.
    fn luu(&self, phien: &PhienLuu) -> impl Future<Output = KetQua<()>> + Send;
    /// Xoá phiên.
    fn xoa(&self) -> impl Future<Output = KetQua<()>> + Send;
}

struct CapMoi {
    truy_cap: BiMat,
    lam_moi: BiMat,
    song: Duration,
    id_token: Option<String>,
}

fn doc_token(than: &[u8]) -> KetQua<CapMoi> {
    let j: serde_json::Value = serde_json::from_slice(than).map_err(|_| SaiThongDiep::KhongPhaiJson)?;
    let chuoi = |k: &'static str| {
        j[k].as_str()
            .filter(|s| !s.is_empty() && s.bytes().all(|b| b.is_ascii_graphic()))
            .map(str::to_owned)
            .ok_or(SaiThongDiep::Truong(k))
    };
    if !chuoi("token_type")?.eq_ignore_ascii_case("bearer") {
        return Err(SaiThongDiep::Truong("token_type").into());
    }
    let song = j["expires_in"]
        .as_u64()
        .filter(|s| (1..=86_400).contains(s))
        .ok_or(SaiThongDiep::Truong("expires_in"))?;
    Ok(CapMoi {
        truy_cap: BiMat::moi(chuoi("access_token")?),
        lam_moi: BiMat::moi(chuoi("refresh_token")?),
        song: Duration::from_secs(song),
        id_token: j["id_token"].as_str().map(str::to_owned),
    })
}

/// Kiểm `id_token` và trả `sub`. Token nhận thẳng từ máy chủ qua TLS ngay trong lượt đổi mã nên không cần kiểm chữ ký (OpenID Connect
/// Core 3.1.3.7 mục 6). Không so `exp` với đồng hồ máy: máy văn phòng sai giờ sẽ không đăng nhập được, mà `nonce` đã buộc token vào
/// đúng lượt này.
fn doc_id_token(t: &str, ch: &CauHinhOidc, nonce: &str) -> KetQua<String> {
    let sai = || Loi::ThongDiep(SaiThongDiep::Truong("id_token"));
    let mut phan = t.split('.');
    let (Some(_), Some(than), Some(_), None) = (phan.next(), phan.next(), phan.next(), phan.next()) else {
        return Err(sai());
    };
    let than = URL_SAFE_NO_PAD.decode(than).map_err(|_| sai())?;
    let j: serde_json::Value = serde_json::from_slice(&than).map_err(|_| sai())?;
    let dung = j["iss"] == ch.issuer.as_str() && j["aud"] == ch.client_id.as_str() && j["nonce"] == nonce;
    match j["sub"].as_str() {
        Some(s) if dung && !s.is_empty() && s.len() <= 255 => Ok(s.to_owned()),
        _ => Err(sai()),
    }
}

/// Máy khách của các tuyến `/token` và `/revoke`.
#[derive(Debug, Clone)]
pub struct KhachOidc {
    ch: CauHinhOidc,
    http: reqwest::Client,
}

impl KhachOidc {
    /// Dựng máy khách; cấu hình sai ⇒ [`Loi::CauHinh`].
    pub fn moi(ch: CauHinhOidc) -> KetQua<Self> {
        ch.kiem()?;
        let http = nen_http(ch.cho_phep_http_cuc_bo)
            .timeout(Duration::from_secs(20))
            .build()
            .map_err(|_| Loi::CauHinh("http"))?;
        Ok(Self { ch, http })
    }

    /// Cấu hình đang dùng.
    #[must_use]
    pub fn cau_hinh(&self) -> &CauHinhOidc {
        &self.ch
    }

    async fn gui(&self, tuyen: &str, truong: &[(&str, &str)]) -> KetQua<PhanHoi> {
        let url = self.ch.doc_url(&format!("{}/{tuyen}", self.ch.issuer))?;
        // Mượn bộ mã hoá truy vấn của `Url` để dựng thân `application/x-www-form-urlencoded`.
        let mut khuon = url.clone();
        khuon.query_pairs_mut().extend_pairs(truong);
        let than = Zeroizing::new(khuon.query().unwrap_or_default().to_owned());
        let yc = self
            .http
            .post(url)
            .header("content-type", "application/x-www-form-urlencoded")
            .body(than.as_bytes().to_vec());
        doc_phan_hoi(yc, TRAN_THAN_OIDC).await
    }

    async fn xin_token(&self, truong: &[(&str, &str)]) -> KetQua<CapMoi> {
        let r = self.gui("token", truong).await?;
        if r.trang_thai == 200 {
            return doc_token(&r.than);
        }
        let loi = serde_json::from_slice::<serde_json::Value>(&r.than)
            .ok()
            .and_then(|j| j["error"].as_str().map(str::to_owned))
            .unwrap_or_default();
        if r.trang_thai == 400 && loi == "invalid_grant" {
            return Err(Loi::DangNhapLai);
        }
        Err(Loi::MayChu {
            trang_thai: r.trang_thai,
            loi,
            cho_giay: r.cho_giay,
        })
    }

    /// Đổi mã lấy phiên. Tiêu thụ cả lượt lẫn mã: máy chủ coi mã trình lại lần hai là bị lộ và thu hồi phiên, nên không thử lại.
    async fn doi_ma(&self, yc: YeuCau, ma: MaUyQuyen) -> KetQua<(PhienLuu, CapMoi)> {
        let t = self
            .xin_token(&[
                ("grant_type", "authorization_code"),
                ("client_id", &self.ch.client_id),
                ("redirect_uri", &self.ch.quay_ve),
                ("code", ma.0.lo()),
                ("code_verifier", yc.verifier.lo()),
            ])
            .await?;
        let id = t.id_token.as_deref().ok_or(SaiThongDiep::Truong("id_token"))?;
        let nguoi_dung = doc_id_token(id, &self.ch, yc.nonce.lo())?;
        let lam_moi = t.lam_moi.clone();
        Ok((PhienLuu { nguoi_dung, lam_moi }, t))
    }

    async fn thu_hoi(&self, lam_moi: &BiMat) -> KetQua<()> {
        let r = self
            .gui(
                "revoke",
                &[("client_id", &self.ch.client_id), ("token", lam_moi.lo())],
            )
            .await?;
        if r.trang_thai == 200 {
            Ok(())
        } else {
            Err(r.thanh_loi())
        }
    }
}

#[derive(Default)]
struct TrongRam {
    phien: Option<PhienLuu>,
    truy_cap: Option<(BiMat, Instant)>,
    /// Kho chưa nhận được refresh token mới nhất: ghi lại ở lượt gọi kế.
    chua_luu: bool,
}

/// Giữ phiên đăng nhập và cấp access token còn hạn.
pub struct GiuPhien<K> {
    khach: KhachOidc,
    kho: K,
    ram: Mutex<TrongRam>,
}

impl<K> fmt::Debug for GiuPhien<K> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("GiuPhien")
    }
}

impl<K: KhoPhien> GiuPhien<K> {
    /// Dựng trên một kho; chưa đọc kho và chưa gọi mạng.
    pub fn moi(khach: KhachOidc, kho: K) -> Self {
        Self {
            khach,
            kho,
            ram: Mutex::new(TrongRam::default()),
        }
    }

    /// Tài khoản đang đăng nhập; `None` khi chưa.
    pub async fn nguoi_dung(&self) -> KetQua<Option<String>> {
        let mut ram = self.ram.lock().await;
        self.nap(&mut ram).await?;
        Ok(ram.phien.as_ref().map(|p| p.nguoi_dung.clone()))
    }

    async fn nap(&self, ram: &mut TrongRam) -> KetQua<()> {
        if ram.phien.is_none() {
            ram.phien = self.kho.doc().await?;
        }
        Ok(())
    }

    /// Hoàn tất đăng nhập, trả `sub`. Kho không ghi được ⇒ trả phiên lại cho máy chủ rồi báo lỗi, để không còn phiên mồ côi.
    pub async fn dang_nhap(&self, yc: YeuCau, ma: MaUyQuyen) -> KetQua<String> {
        let mut ram = self.ram.lock().await;
        let (phien, t) = self.khach.doi_ma(yc, ma).await?;
        if let Err(e) = self.kho.luu(&phien).await {
            let _ = self.khach.thu_hoi(&phien.lam_moi).await;
            return Err(e);
        }
        let ai = phien.nguoi_dung.clone();
        *ram = TrongRam {
            phien: Some(phien),
            truy_cap: Some((t.truy_cap, Instant::now() + t.song)),
            chua_luu: false,
        };
        Ok(ai)
    }

    /// Access token còn hạn, làm mới nếu cần. Chưa đăng nhập hoặc phiên bị thu hồi ⇒ [`Loi::DangNhapLai`]; mất mạng ⇒ lỗi tạm, phiên
    /// giữ nguyên.
    pub async fn truy_cap(&self) -> KetQua<BiMat> {
        self.cap(None).await
    }

    /// Sau khi API trả 401 cho `cu`: lấy token khác. Nơi gọi khác đã làm mới rồi thì dùng luôn token đó, không xoay thêm lượt nữa.
    pub async fn truy_cap_sau_401(&self, cu: &BiMat) -> KetQua<BiMat> {
        self.cap(Some(cu)).await
    }

    async fn cap(&self, bo: Option<&BiMat>) -> KetQua<BiMat> {
        let mut ram = self.ram.lock().await;
        self.nap(&mut ram).await?;
        let phien = ram.phien.clone().ok_or(Loi::DangNhapLai)?;
        if ram.chua_luu {
            ram.chua_luu = self.kho.luu(&phien).await.is_err();
        }
        if let Some((t, han)) = &ram.truy_cap
            && bo != Some(t)
            && Instant::now() + DU_PHONG < *han
        {
            return Ok(t.clone());
        }
        let xin = [
            ("grant_type", "refresh_token"),
            ("client_id", self.khach.ch.client_id.as_str()),
            ("refresh_token", phien.lam_moi.lo()),
        ];
        let t = match self.khach.xin_token(&xin).await {
            Err(Loi::DangNhapLai) => {
                // Quên trong RAM kể cả khi kho không xoá được; token còn trong kho đã chết ở máy chủ.
                *ram = TrongRam::default();
                self.kho.xoa().await?;
                return Err(Loi::DangNhapLai);
            }
            r => r?,
        };
        let moi = PhienLuu {
            nguoi_dung: phien.nguoi_dung,
            lam_moi: t.lam_moi,
        };
        // Kho lỗi lúc này: token cũ đã bị xoay nên vẫn dùng token mới trong RAM và ghi lại ở lượt sau.
        ram.chua_luu = self.kho.luu(&moi).await.is_err();
        ram.phien = Some(moi);
        ram.truy_cap = Some((t.truy_cap.clone(), Instant::now() + t.song));
        Ok(t.truy_cap)
    }

    /// Đăng xuất: xoá ở máy trước, rồi báo máy chủ. `Ok(false)` ⇒ máy đã sạch nhưng máy chủ chưa xác nhận (mất mạng).
    pub async fn dang_xuat(&self) -> KetQua<bool> {
        let mut ram = self.ram.lock().await;
        let phien = match ram.phien.take() {
            Some(p) => Some(p),
            // Kho đọc lỗi vẫn phải xoá được.
            None => self.kho.doc().await.unwrap_or_default(),
        };
        *ram = TrongRam::default();
        self.kho.xoa().await?;
        match phien {
            Some(p) => Ok(self.khach.thu_hoi(&p.lam_moi).await.is_ok()),
            None => Ok(true),
        }
    }
}
