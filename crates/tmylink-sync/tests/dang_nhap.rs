//! Đăng nhập OIDC với máy chủ giả giữ đúng luật của `id.xanuicam.vn`: PKCE S256, xoay refresh token, dùng lại token cũ là thu hồi
//! phiên. Mọi giá trị đều là dữ liệu giả.
#![cfg(feature = "mang")]
#![allow(clippy::unwrap_used, clippy::unused_async_trait_impl)]

use std::collections::HashMap;
use std::sync::{Arc, Mutex};

use base64::Engine as _;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use sha2::{Digest as _, Sha256};
use tmylink_sync::dang_nhap::{BiMat, CauHinhOidc, GiuPhien, KhachOidc, KhoPhien, PhienLuu, YeuCau};
use tmylink_sync::{KetQua, Loi};
use wiremock::matchers::any;
use wiremock::{Mock, MockServer, Request, ResponseTemplate};

const QUAY_VE: &str = "vn.xanuicam.thu:/callback";

#[derive(Default)]
struct TrangThai {
    challenge: String,
    nonce: String,
    issuer: String,
    /// Số thứ tự refresh token hiện hành; 0 ⇒ không có phiên.
    luot: u32,
    lan_lam_moi: u32,
    da_thu_hoi: bool,
    song: u64,
    /// Khác 0 ⇒ mọi yêu cầu trả mã này.
    hong: u16,
    aud: Option<String>,
}

type Chung = Arc<Mutex<TrangThai>>;

fn truong(r: &Request) -> HashMap<String, String> {
    let u = reqwest::Url::parse(&format!("http://x/?{}", String::from_utf8_lossy(&r.body))).unwrap();
    u.query_pairs().into_owned().collect()
}

fn tra_loi(tt: &Chung, r: &Request) -> ResponseTemplate {
    let mut t = tt.lock().unwrap();
    if t.hong != 0 {
        return ResponseTemplate::new(t.hong);
    }
    let f = truong(r);
    assert_eq!(f["client_id"], "thu-client");
    let sai = || ResponseTemplate::new(400).set_body_json(serde_json::json!({"error": "invalid_grant"}));
    if r.url.path().ends_with("/revoke") {
        t.da_thu_hoi = true;
        return ResponseTemplate::new(200).set_body_json(serde_json::json!({}));
    }
    let mut id_token = None;
    if f["grant_type"] == "authorization_code" {
        let dung = URL_SAFE_NO_PAD.encode(Sha256::digest(f["code_verifier"].as_bytes())) == t.challenge;
        if !dung || f["code"] != "ma-thu" || f["redirect_uri"] != QUAY_VE {
            return sai();
        }
        let than = serde_json::json!({
            "iss": t.issuer, "aud": t.aud.clone().unwrap_or("thu-client".into()), "nonce": t.nonce, "sub": "7",
        });
        id_token = Some(format!("e30.{}.x", URL_SAFE_NO_PAD.encode(than.to_string())));
    } else {
        t.lan_lam_moi += 1;
        if t.da_thu_hoi || f["refresh_token"] != format!("rt-{}", t.luot) {
            t.da_thu_hoi = true;
            return sai();
        }
    }
    t.luot += 1;
    ResponseTemplate::new(200).set_body_json(serde_json::json!({
        "token_type": "Bearer", "expires_in": t.song, "id_token": id_token,
        "access_token": format!("at-{}", t.luot), "refresh_token": format!("rt-{}", t.luot),
    }))
}

#[derive(Clone, Default)]
struct KhoGia {
    phien: Arc<Mutex<Option<PhienLuu>>>,
    hong: Arc<Mutex<bool>>,
}

impl KhoGia {
    fn kiem(&self) -> KetQua<()> {
        if *self.hong.lock().unwrap() {
            Err(Loi::Ky)
        } else {
            Ok(())
        }
    }
    fn token(&self) -> Option<String> {
        self.phien
            .lock()
            .unwrap()
            .as_ref()
            .map(|p| p.lam_moi.lo().to_owned())
    }
}

impl KhoPhien for KhoGia {
    async fn doc(&self) -> KetQua<Option<PhienLuu>> {
        self.kiem()?;
        Ok(self.phien.lock().unwrap().clone())
    }
    async fn luu(&self, phien: &PhienLuu) -> KetQua<()> {
        self.kiem()?;
        *self.phien.lock().unwrap() = Some(phien.clone());
        Ok(())
    }
    async fn xoa(&self) -> KetQua<()> {
        self.kiem()?;
        *self.phien.lock().unwrap() = None;
        Ok(())
    }
}

struct San {
    _may: MockServer,
    tt: Chung,
    kho: KhoGia,
    khach: KhachOidc,
}

impl San {
    async fn moi(song: u64) -> Self {
        let may = MockServer::start().await;
        let issuer = format!("{}/api/oidc", may.uri());
        let tt: Chung = Arc::new(Mutex::new(TrangThai {
            song,
            issuer: issuer.clone(),
            ..Default::default()
        }));
        let t2 = tt.clone();
        Mock::given(any())
            .respond_with(move |r: &Request| tra_loi(&t2, r))
            .mount(&may)
            .await;
        let khach = KhachOidc::moi(CauHinhOidc {
            issuer,
            trang_uy_quyen: format!("{}/authorize", may.uri()),
            client_id: "thu-client".into(),
            quay_ve: QUAY_VE.into(),
            cho_phep_http_cuc_bo: true,
        })
        .unwrap();
        Self {
            _may: may,
            tt,
            kho: KhoGia::default(),
            khach,
        }
    }

    fn giu(&self) -> GiuPhien<KhoGia> {
        GiuPhien::moi(self.khach.clone(), self.kho.clone())
    }

    /// Mở lượt đăng nhập như trình duyệt: máy chủ nhớ `code_challenge`, `nonce`; trả lượt + địa chỉ quay về.
    fn mo(&self) -> (YeuCau, String) {
        let ch = self.khach.cau_hinh();
        let yc = YeuCau::moi(ch).unwrap();
        let u = reqwest::Url::parse(yc.dia_chi()).unwrap();
        let q: HashMap<_, _> = u.query_pairs().into_owned().collect();
        assert_eq!(q["code_challenge_method"], "S256");
        assert_eq!(q["response_type"], "code");
        assert_eq!(q["redirect_uri"], QUAY_VE);
        let mut t = self.tt.lock().unwrap();
        t.challenge.clone_from(&q["code_challenge"]);
        t.nonce.clone_from(&q["nonce"]);
        let ve = format!("{QUAY_VE}?code=ma-thu&state={}&iss={}", q["state"], ch.issuer);
        (yc, ve)
    }

    async fn vao(&self, g: &GiuPhien<KhoGia>) -> KetQua<String> {
        let (yc, ve) = self.mo();
        let ma = yc.doc_quay_ve(self.khach.cau_hinh(), &ve)?;
        g.dang_nhap(yc, ma).await
    }
}

#[tokio::test]
async fn dang_nhap_roi_dung_lai_token_con_han() {
    let s = San::moi(600).await;
    let g = s.giu();
    assert!(matches!(g.truy_cap().await, Err(Loi::DangNhapLai)));
    assert_eq!(s.vao(&g).await.unwrap(), "7");
    assert_eq!(g.truy_cap().await.unwrap().lo(), "at-1");
    assert_eq!(s.tt.lock().unwrap().lan_lam_moi, 0);
    assert_eq!(s.kho.token().as_deref(), Some("rt-1"));
}

#[tokio::test]
async fn mo_lai_app_lam_moi_va_luu_token_xoay() {
    let s = San::moi(600).await;
    s.vao(&s.giu()).await.unwrap();
    let g = s.giu();
    assert_eq!(g.nguoi_dung().await.unwrap().as_deref(), Some("7"));
    assert_eq!(g.truy_cap().await.unwrap().lo(), "at-2");
    assert_eq!(s.kho.token().as_deref(), Some("rt-2"));
}

#[tokio::test]
async fn nhieu_noi_goi_cung_luc_chi_lam_moi_mot_lan() {
    let s = San::moi(600).await;
    s.vao(&s.giu()).await.unwrap();
    let g = s.giu();
    let (a, b, c) = tokio::join!(g.truy_cap(), g.truy_cap(), g.truy_cap());
    assert!([a, b, c].into_iter().all(|t| t.unwrap().lo() == "at-2"));
    // Hai nơi cùng nhận 401 cho một token: chỉ lượt đầu xoay.
    let cu = BiMat::moi("at-2".into());
    let (a, b) = tokio::join!(g.truy_cap_sau_401(&cu), g.truy_cap_sau_401(&cu));
    assert_eq!((a.unwrap().lo(), b.unwrap().lo()), ("at-3", "at-3"));
    assert_eq!(s.tt.lock().unwrap().lan_lam_moi, 2);
}

#[tokio::test]
async fn token_sap_het_han_duoc_lam_moi_som() {
    let s = San::moi(30).await;
    let g = s.giu();
    s.vao(&g).await.unwrap();
    assert_eq!(g.truy_cap().await.unwrap().lo(), "at-2");
}

#[tokio::test]
async fn bi_thu_hoi_thi_xoa_kho_con_loi_tam_thi_giu() {
    let s = San::moi(600).await;
    s.vao(&s.giu()).await.unwrap();
    let g = s.giu();
    s.tt.lock().unwrap().hong = 503;
    assert!(g.truy_cap().await.unwrap_err().la_tam());
    assert_eq!(s.kho.token().as_deref(), Some("rt-1"));
    {
        let mut t = s.tt.lock().unwrap();
        t.hong = 0;
        t.da_thu_hoi = true;
    }
    assert!(matches!(g.truy_cap().await, Err(Loi::DangNhapLai)));
    assert_eq!(s.kho.token(), None);
}

#[tokio::test]
async fn kho_loi_luc_xoay_thi_luu_lai_luot_sau() {
    let s = San::moi(600).await;
    s.vao(&s.giu()).await.unwrap();
    let g = s.giu();
    g.nguoi_dung().await.unwrap();
    *s.kho.hong.lock().unwrap() = true;
    assert_eq!(g.truy_cap().await.unwrap().lo(), "at-2");
    assert_eq!(s.kho.token().as_deref(), Some("rt-1"));
    *s.kho.hong.lock().unwrap() = false;
    assert_eq!(g.truy_cap().await.unwrap().lo(), "at-2");
    assert_eq!(s.kho.token().as_deref(), Some("rt-2"));
}

#[tokio::test]
async fn kho_loi_luc_dang_nhap_thi_tra_phien_lai_may_chu() {
    let s = San::moi(600).await;
    *s.kho.hong.lock().unwrap() = true;
    assert!(s.vao(&s.giu()).await.is_err());
    assert!(s.tt.lock().unwrap().da_thu_hoi);
}

#[tokio::test]
async fn dang_xuat_xoa_may_ca_khi_may_chu_khong_tra_loi() {
    let s = San::moi(600).await;
    let g = s.giu();
    s.vao(&g).await.unwrap();
    s.tt.lock().unwrap().hong = 503;
    assert!(!g.dang_xuat().await.unwrap());
    assert_eq!(s.kho.token(), None);
    assert!(matches!(g.truy_cap().await, Err(Loi::DangNhapLai)));

    s.tt.lock().unwrap().hong = 0;
    s.vao(&g).await.unwrap();
    assert!(g.dang_xuat().await.unwrap());
    assert!(s.tt.lock().unwrap().da_thu_hoi);
}

#[tokio::test]
async fn id_token_cua_ung_dung_khac_bi_tu_choi() {
    let s = San::moi(600).await;
    s.tt.lock().unwrap().aud = Some("ung-dung-khac".into());
    assert!(matches!(s.vao(&s.giu()).await, Err(Loi::ThongDiep(_))));
    assert_eq!(s.kho.token(), None);
}

#[tokio::test]
async fn dia_chi_quay_ve_la_bi_bo_qua_luot_van_dung_duoc() {
    let s = San::moi(600).await;
    let ch = s.khach.cau_hinh();
    let (yc, ve) = s.mo();
    let state = ve
        .split("state=")
        .nth(1)
        .unwrap()
        .split('&')
        .next()
        .unwrap()
        .to_owned();
    let iss = &ch.issuer;
    for sai in [
        QUAY_VE.to_owned(),
        format!("{QUAY_VE}?code=x&state=khac&iss={iss}"),
        format!("{QUAY_VE}?code=x&iss={iss}"),
        format!("{QUAY_VE}?code=x&state={state}"),
        format!("{QUAY_VE}?code=x&state={state}&iss=https://la.example"),
        format!("{QUAY_VE}?code=x&code=y&state={state}&iss={iss}"),
        format!("{QUAY_VE}?state={state}&iss={iss}"),
        format!("vn.xanuicam.thu:/khac?code=x&state={state}&iss={iss}"),
        format!("{ve}&dem={}", "a".repeat(5000)),
    ] {
        assert!(
            matches!(yc.doc_quay_ve(ch, &sai), Err(Loi::DangNhap("khong_khop"))),
            "{sai}"
        );
    }
    let huy = format!("{QUAY_VE}?error=access_denied&state={state}");
    assert!(matches!(yc.doc_quay_ve(ch, &huy), Err(Loi::DangNhap("tu_choi"))));
    let ma = yc.doc_quay_ve(ch, &ve).unwrap();
    assert_eq!(s.giu().dang_nhap(yc, ma).await.unwrap(), "7");
}

#[tokio::test]
async fn khong_in_bi_mat_va_moi_luot_mot_khac() {
    let s = San::moi(600).await;
    let (a, ve) = s.mo();
    let (b, _) = s.mo();
    assert_ne!(a.dia_chi(), b.dia_chi());
    let ma = a.doc_quay_ve(s.khach.cau_hinh(), &ve).unwrap();
    assert!(!format!("{ma:?}").contains("ma-thu"));
    assert!(!format!("{:?}", BiMat::moi("rt-1".into())).contains("rt-1"));
}

#[test]
fn cau_hinh_sai_bi_tu_choi() {
    let dung = CauHinhOidc {
        issuer: "https://id.example/api/oidc".into(),
        trang_uy_quyen: "https://id.example/authorize".into(),
        client_id: "thu".into(),
        quay_ve: "http://127.0.0.1:1234/callback".into(),
        cho_phep_http_cuc_bo: false,
    };
    assert!(KhachOidc::moi(dung.clone()).is_ok());
    for sai in [
        CauHinhOidc {
            issuer: "http://id.example/api/oidc".into(),
            ..dung.clone()
        },
        CauHinhOidc {
            issuer: "https://a:b@id.example/api/oidc".into(),
            ..dung.clone()
        },
        CauHinhOidc {
            trang_uy_quyen: "http://127.0.0.1/authorize".into(),
            ..dung.clone()
        },
        CauHinhOidc {
            quay_ve: "https://id.example/callback".into(),
            ..dung.clone()
        },
        CauHinhOidc {
            quay_ve: "http://10.0.0.1/callback".into(),
            ..dung.clone()
        },
        CauHinhOidc {
            quay_ve: "app:/callback".into(),
            ..dung.clone()
        },
        CauHinhOidc {
            client_id: String::new(),
            ..dung.clone()
        },
    ] {
        assert!(matches!(KhachOidc::moi(sai), Err(Loi::CauHinh(_))));
    }
}
