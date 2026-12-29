#!/usr/bin/env bash
# Kiểm gói Android đã dựng (chưa cần ký): quyền gộp, dịch vụ đánh thức FCM, mã đo lường, cấu hình Firebase, bí danh kích hoạt
# (trạng thái bật của bí danh chỉ đọc được ở APK).
# Dùng ở flutter.yml và release.yml. Cách gọi: kiem-goi-android.sh <github|play> <tệp .apk|.aab>
set -euo pipefail
kenh=${1:?thiếu kênh}; goi=${2:?thiếu tệp gói}
case "$kenh" in github|play) ;; *) echo "kênh lạ: $kenh" >&2; exit 2 ;; esac
[ -s "$goi" ] || { echo "::error::Không có gói $goi" >&2; exit 1; }
tam=$(mktemp -d); trap 'rm -rf "$tam"' EXIT
aapt2=$(find "${ANDROID_HOME:?}/build-tools" -name aapt2 | sort -V | tail -1)
loi=0
bao() { echo "::error::$(basename "$goi"): $1"; loi=1; }

# Quyền được phép có trong manifest gộp. Thêm quyền ⇒ cập nhật THREAT_MODEL và khai báo cửa hàng cùng PR.
cat > "$tam/cho-phep" <<'Q'
android.permission.INTERNET
android.permission.ACCESS_NETWORK_STATE
android.permission.CAMERA
android.permission.POST_NOTIFICATIONS
android.permission.RECEIVE_BOOT_COMPLETED
android.permission.USE_BIOMETRIC
android.permission.USE_FINGERPRINT
android.permission.VIBRATE
android.permission.WAKE_LOCK
com.google.android.c2dm.permission.RECEIVE
com.tsumind.tmylink.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION
Q
[ "$kenh" = play ] || echo android.permission.REQUEST_INSTALL_PACKAGES >> "$tam/cho-phep"

case "$goi" in
  *.apk)
    "$aapt2" dump permissions "$goi" | sed -n "s/^uses-permission[^:]*: name='\([^']*\)'.*/\1/p" | sort -u > "$tam/quyen"
    "$aapt2" dump xmltree --file AndroidManifest.xml "$goi" > "$tam/manifest"
    cp "$tam/manifest" "$tam/cay"
    "$aapt2" dump resources "$goi" > "$tam/tai-nguyen"
    mau='string/%s\b'
    grep -A4 'name(0x01010003)="[^"]*\.UnitActivationLink"' "$tam/manifest" > "$tam/bi-danh" || bao "thiếu bí danh UnitActivationLink"
    grep -q 'enabled(0x0101000e)=true' "$tam/bi-danh" || bao "bí danh UnitActivationLink chưa bật"
    ;;
  *.aab)
    # Manifest và tài nguyên của AAB là protobuf: chuỗi nằm nguyên văn, byte độ dài đứng trước có thể trông như một chữ cái.
    unzip -p "$goi" base/manifest/AndroidManifest.xml > "$tam/manifest"
    unzip -p "$goi" base/resources.pb > "$tam/tai-nguyen"
    # Xếp hai tệp trên thành APK dạng protobuf thì aapt2 đọc được cây manifest.
    mkdir "$tam/proto"; cp "$tam/manifest" "$tam/proto/AndroidManifest.xml"; cp "$tam/tai-nguyen" "$tam/proto/resources.pb"
    (cd "$tam/proto" && zip -q ../proto.apk AndroidManifest.xml resources.pb)
    "$aapt2" dump xmltree --file AndroidManifest.xml "$tam/proto.apk" > "$tam/cay"
    # Ba quyền dưới chỉ là khoá bảo vệ thành phần của thư viện, app không xin; AAB không tách được hai loại.
    printf '%s\n' android.permission.DUMP android.permission.BIND_JOB_SERVICE com.google.android.c2dm.permission.SEND >> "$tam/cho-phep"
    mau='%s'
    grep -aq 'com\.tsumind\.tmylink\.UnitActivationLink' "$tam/manifest" || bao "thiếu bí danh UnitActivationLink"
    grep -aoE '[A-Za-z0-9_.]*\.permission\.[A-Z0-9_]+|com\.android\.vending\.[A-Z_]+' "$tam/manifest" | sort -u > "$tam/quyen" || true
    ;;
  *) echo "tệp lạ: $goi" >&2; exit 2 ;;
esac
[ -s "$tam/quyen" ] || bao "không đọc được quyền"

while read -r q; do
  dat=0
  while read -r c; do
    case "$q" in "$c"|?"$c") dat=1; break ;; esac
  done < "$tam/cho-phep"
  [ "$dat" = 1 ] || bao "quyền ngoài danh sách cho phép: $q"
done < "$tam/quyen"
if [ "$kenh" = github ]; then
  grep -q 'REQUEST_INSTALL_PACKAGES$' "$tam/quyen" || bao "thiếu quyền cài gói"
fi

grep -aq 'com\.tsumind\.tmylink\.WakeService' "$tam/manifest" || bao "thiếu WakeService"
# thuoc_tinh <loại phần tử> <android:name> <thuộc tính=giá trị>: phần tử đó phải mang đúng thuộc tính (thứ tự thuộc tính tuỳ ý).
thuoc_tinh() {
  awk -v loai="$1" -v ten="name(0x01010003)=\"$2\"" -v tt="$3" '
    function chot() { if (dung && co_ten && co_tt) dat = 1 }
    /^ *E: / { chot(); dung = ($2 == loai); co_ten = co_tt = 0; next }
    /^ *A: / && dung { if (index($0, ten)) co_ten = 1; if ($0 ~ tt "( |$)") co_tt = 1 }
    END { chot(); exit !dat }' "$tam/cay"
}
thuoc_tinh service com.tsumind.tmylink.WakeService 'exported.0x01010010.=false' || bao "WakeService không khai exported=false"
for khoa in firebase_messaging_auto_init_enabled firebase_data_collection_default_enabled delivery_metrics_exported_to_big_query_enabled \
  firebase_messaging_notification_delegation_enabled; do
  thuoc_tinh meta-data "$khoa" 'value.0x01010024.=false' || bao "$khoa phải là false"
done
if grep -aEqi 'crashlytics|AppMeasurement|google_analytics|AD_ID' "$tam/manifest"; then bao "có mã đo lường"; fi
for chuoi in project_id google_app_id gcm_defaultSenderId google_api_key; do
  grep -aq "${mau/\%s/$chuoi}" "$tam/tai-nguyen" || bao "thiếu chuỗi $chuoi"
done
unzip -l "$goi" > "$tam/ds"
grep -q 'lib/arm64-v8a/libtmylink_ffi.so' "$tam/ds" || bao "thiếu lõi Rust"
[ "$loi" = 0 ] && echo "ĐẠT: $(basename "$goi") ($kenh), $(wc -l < "$tam/quyen") quyền"
exit "$loi"
