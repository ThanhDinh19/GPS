# FMap — Chia sẻ vị trí với bạn bè (Flutter + Firebase)

Ứng dụng di động cho phép đăng ký, kết bạn và chia sẻ vị trí mới nhất với những người bạn được cho phép,
kể cả khi app chạy nền / khóa màn hình (trong giới hạn của Android/iOS).
Kế hoạch gốc: [docs/ke_hoach_app_dinh_vi_ban_be_flutter.md](docs/ke_hoach_app_dinh_vi_ban_be_flutter.md).

## Tính năng (MVP)

| Nhóm | Đã có |
|---|---|
| Tài khoản | Đăng ký, đăng nhập, đăng xuất, quên mật khẩu, username duy nhất, tên hiển thị, ảnh đại diện |
| Bạn bè | Tìm theo username, gửi / nhận / chấp nhận / từ chối / hủy lời mời, hủy kết bạn, chặn / bỏ chặn; chống trùng lặp, tự mời mình, race condition (2 người mời nhau cùng lúc → tự thành bạn) |
| Bản đồ | OpenStreetMap (flutter_map, không cần key), vị trí của mình, marker bạn bè (chữ cái đầu + viền màu theo độ mới; bấm để xem tên + thời điểm cập nhật), vòng tròn sai số, danh sách bạn bè kéo lên, "Xem tất cả" |
| Chia sẻ | Bật/tắt; "Tất cả bạn bè" hoặc "Chỉ người được chọn" — **theo nhóm bạn** (vd "Gia đình") và/hoặc từng người; realtime; nhãn "đang cập nhật / X phút trước / vị trí cũ / không chia sẻ"; tắt chia sẻ ⇒ xóa vị trí trên server |
| Chạy nền | Android: foreground service loại `location` + thông báo cố định; iOS: Background Modes › Location updates; luồng xin quyền "Cho phép mọi lúc" có giải thích trước |
| Ghi chú | Tab "Ghi chú" — ghi chú nhanh **riêng tư mỗi người** (`notes/{uid}/items`); thêm / sửa / xóa, tự lưu khi rời màn hình, realtime |
| Phân quyền | Tài khoản admin (`admin@gmail.com`) phân quyền tab cho từng người trong Cài đặt › Phân quyền; mỗi tài khoản chỉ thấy tab được cấp (tab Cài đặt luôn hiển thị) — xem [docs/phan-quyen.md](docs/phan-quyen.md) |
| Offline | Hàng đợi ghi offline của Firestore (lưu trên đĩa, tự đồng bộ); UI hiển thị "Đang chờ mạng để đồng bộ" |
| Quyền riêng tư | Security Rules chặt (có bộ test), chính sách quyền riêng tư trong app |
| Thông báo | FCM qua Cloud Functions: lời mời kết bạn, được chấp nhận; badge số lời mời trong app |

Quy tắc gửi vị trí (mục 8 kế hoạch) nằm ở [lib/core/constants/app_constants.dart](lib/core/constants/app_constants.dart)
và [lib/features/location_sharing/domain/upload_policy.dart](lib/features/location_sharing/domain/upload_policy.dart):
di chuyển ≥ 25 m và cách lần trước ≥ 15 s; đứng yên gửi "nhịp tim" mỗi 2 phút; bỏ vị trí sai số > 100 m
(trừ khi đã 5 phút không có vị trí tốt).

## Kiến trúc

```
lib/
├── main.dart                 # Khởi tạo Firebase (thật hoặc Emulator)
├── firebase_options.dart     # Cấu hình Firebase thật (sinh bởi `flutterfire configure`)
├── app/                      # app.dart (wiring Provider), router.dart (go_router), home_shell, theme
├── core/                     # constants, errors (thông điệp tiếng Việt), utils, config emulator
├── data/
│   ├── models/               # AppUser, FriendRequest, Friendship, FriendGroup, UserLocation, SharingSettings
│   ├── repositories/         # User, Friend, Group, Location, Account (truy cập Firestore/Storage)
│   └── firebase/             # ID tài liệu deterministic
├── features/
│   ├── auth/                 # SessionController + màn hình đăng nhập/đăng ký/quên mật khẩu
│   ├── profile/              # Tạo hồ sơ (username), sửa hồ sơ/avatar
│   ├── friends/              # FriendsController, FriendGroupsController + màn hình bạn bè, tìm kiếm, nhóm, đã chặn
│   ├── location_sharing/     # PermissionController, SharingController, LocationTrackingController, UploadPolicy
│   ├── map/                  # FriendLocationsController + bản đồ, marker, thẻ trạng thái
│   ├── notifications/        # FCM
│   └── settings/             # Cài đặt, chính sách quyền riêng tư
└── shared/                   # widgets & extensions dùng chung
firestore.rules · storage.rules · firestore.indexes.json · firebase.json
functions/                    # Cloud Functions gửi FCM
firestore-tests/              # Test Security Rules (Firestore Emulator)
test/                         # Unit + widget test Flutter
.github/workflows/ci.yml      # CI: analyze, test, test Rules, build APK
```

State management: **Provider + ChangeNotifier**. Các controller sống suốt vòng đời app và được
`bindUser(uid)` lại khi đăng nhập/đăng xuất (xem [lib/app/app.dart](lib/app/app.dart)).

### Dữ liệu Firestore

| Collection | Nội dung | Ai đọc |
|---|---|---|
| `users/{uid}` | hồ sơ công khai | người đã đăng nhập |
| `usernames/{username}` | `{uid}` — giữ chỗ username | người đã đăng nhập (get) |
| `friendRequests/{from_to}` | `pending/accepted/declined/cancelled` | 2 người liên quan |
| `friendships/{a_b}` | `members` (a < b) | 2 thành viên |
| `locationSharing/{uid}` | bật/tắt, chế độ, `selectedUids`, `selectedGroupIds`, `allowedViewerUids` (= chọn lẻ ∪ thành viên nhóm đã chọn — Rules chỉ kiểm tra trường này) | **chỉ chủ sở hữu** |
| `friendGroups/{uid}` | danh sách nhóm bạn `{id, name, members}` | **chỉ chủ sở hữu** |
| `locations/{uid}` | vị trí MỚI NHẤT (không lịch sử) | chủ sở hữu + bạn bè được phép (chỉ `get`, cấm `list`) |
| `blocks/{uid}/blocked/{other}` | danh sách chặn | chủ sở hữu |
| `fcmTokens/{uid}` | token thông báo | chủ sở hữu |

## 0. Lưu ý môi trường build (Windows)

- **JDK**: Android Studio 2026 kèm JDK 25, nhưng Gradle 8.12 (template Flutter 3.32) chưa hỗ trợ Java 25
  (lỗi khó hiểu `What went wrong: 25.0.4`). Cho Flutter dùng JDK 21:
  ```bash
  flutter config --jdk-dir "C:\Program Files\Java\jdk-21"
  ```
- Đã chỉnh sẵn trong project để tương thích Firebase Android SDK mới:
  Kotlin Gradle Plugin **2.3.20** (`android/settings.gradle.kts`), `compilerOptions` DSL, NDK 27,
  `minSdk 24`, `kotlin.incremental=false` (project ở ổ E: còn pub cache ở ổ C: làm hỏng cache incremental).
- `permission_handler` được giữ ở **^12** vì bản 13 kéo theo `permission_handler_android` 14 yêu cầu AGP 9.
  Khi nâng Flutter (AGP 9) có thể nâng lại.

## 1. Firebase thật (mặc định)

App đã kết nối project **`friendmap-33d2be`** (console:
<https://console.firebase.google.com/project/friendmap-33d2be/overview>):

| Thành phần | Trạng thái |
|---|---|
| App Android + iOS `com.friendmap.app` | đã đăng ký — [lib/firebase_options.dart](lib/firebase_options.dart), `android/app/google-services.json` |
| Authentication — Email/Password | đã bật (khai báo trong `firebase.json` › `auth`) |
| Cloud Firestore `(default)` | `asia-southeast1` (Singapore), bật chống xóa nhầm; rules + index đã deploy |
| Cloud Storage (ảnh đại diện) | **chưa** — project mới cần gói **Blaze**; chưa có thì app báo "chưa bật lưu trữ ảnh" |
| Cloud Functions (thông báo đẩy) | **chưa** — cần gói **Blaze** |

Chạy / build không cần tham số gì thêm:

```bash
flutter run                        # máy ảo hoặc điện thoại đang cắm
flutter build apk --release        # → build/app/outputs/flutter-apk/app-release.apk
```

APK release hiện ký bằng khóa debug — đủ để cài thử (bật "Cài ứng dụng không rõ nguồn gốc"),
**chưa** đưa lên Google Play được.

Lệnh quản trị (Firebase CLI cài cục bộ trong `firestore-tests/`; trên PowerShell dùng `firebase.cmd`):

```bash
FB=./firestore-tests/node_modules/.bin/firebase
$FB login --reauth                                  # khi phiên đăng nhập hết hạn
$FB deploy --only auth,firestore                    # sau khi sửa firestore.rules / indexes
# Sau khi nâng cấp Blaze:
#   Console › Storage › Get started (chọn cùng vùng), rồi:  $FB deploy --only storage
#   cd functions && npm install && cd .. && $FB deploy --only functions
```

**iOS**: trên máy Mac chạy lại `flutterfire configure --project=friendmap-33d2be` để thêm
`GoogleService-Info.plist` vào project Xcode (bước này không làm được trên Windows), và tải
APNs key lên Firebase (Project settings › Cloud Messaging) để có thông báo đẩy.

**Đổi sang project khác**: `flutterfire configure --project=<id>`, sửa `.firebaserc`, rồi deploy như trên.

## 2. Chạy thử với Firebase Emulator (không đụng dữ liệu thật)

Cần: Flutter 3.32+, Node 18+, Java 21, Android emulator.

```bash
# Cửa sổ 1 — Firebase Emulator (Auth, Firestore, Storage) + giao diện http://localhost:4000
cd firestore-tests && npm install && cd ..
./firestore-tests/node_modules/.bin/firebase emulators:start --only auth,firestore,storage

# Cửa sổ 2 — chạy app ở chế độ emulator
flutter run --dart-define=USE_EMULATOR=true
```

- App vẫn dùng **project ID thật** (Android tự khởi tạo Firebase từ `google-services.json`) nhưng
  Auth/Firestore/Storage đều trỏ về Emulator, nên không đọc/ghi dữ liệu thật. Vì vậy khởi động
  Emulator bằng project mặc định trong `.firebaserc` (không thêm `--project demo-…`) để dữ liệu hiện
  đúng trong giao diện Emulator.
- Android emulator truy cập máy tính qua `10.0.2.2` (mặc định). Điện thoại thật cùng mạng LAN:
  thêm `--dart-define=EMULATOR_HOST=<IP máy tính>`.
- Đặt vị trí giả cho Android emulator: Extended controls (…) › Location.
- Chế độ emulator không có thông báo đẩy (FCM).

## 3. Bản đồ (OpenStreetMap)

Bản đồ dùng [`flutter_map`](https://pub.dev/packages/flutter_map) với ảnh nền từ máy chủ công cộng của
OpenStreetMap — **không cần API key, không cần thẻ thanh toán**. Cấu hình nằm ở `MapTiles` trong
[lib/features/map/presentation/map_screen.dart](lib/features/map/presentation/map_screen.dart).

- Tuân thủ [chính sách sử dụng của OSM](https://operations.osmfoundation.org/policies/tiles):
  User-Agent định danh app (`com.friendmap.app`), ảnh bản đồ được lưu cache trên máy
  (mặc định của flutter_map), dòng ghi công "© OpenStreetMap contributors" luôn hiển thị.
- Ô bản đồ tải lỗi (mở app lúc mất mạng) được tự tải lại, chờ giãn dần 5 s → 2 phút
  ([tile_retry.dart](lib/features/map/presentation/tile_retry.dart)).
- **Chỉ đường tới bạn bè**: chạm vào một người bạn (trên bản đồ hoặc trong danh sách) → vẽ đường đi
  theo phố từ vị trí của mình tới người đó, kèm thời gian và quãng đường; chọn đi xe / xe đạp / đi bộ.
  Đường đi lấy từ máy chủ OSRM công cộng của FOSSGIS (`routing.openstreetmap.de`, cùng máy chủ
  openstreetmap.org dùng) — không cần key
  ([route_service.dart](lib/features/map/data/route_service.dart)). Chỉ tìm lại đường khi một bên
  di chuyển ≥ 150 m và cách lần trước ≥ 30 s; mất mạng thì vẽ đường thẳng nét đứt.
  Máy chủ chỉ cho lượng dùng nhỏ (tối đa 1 yêu cầu/giây) và yêu cầu ghi công + liên kết
  "Sửa bản đồ" (đã có trên thẻ chỉ đường). Khi phát hành rộng, đổi `OsrmRouteService.baseUrl` sang máy
  chủ OSRM riêng hoặc dịch vụ trả phí.
- **Giới hạn**: máy chủ OSM công cộng chỉ dành cho lượng dùng nhỏ (nhóm bạn bè). Khi phát hành rộng,
  đổi `MapTiles.urlTemplate` + `attribution` sang nhà cung cấp khác (MapTiler, Stadia Maps,
  Thunderforest… — có gói miễn phí kèm key) hoặc quay lại Google Maps.

## 4. Kiểm thử

```bash
flutter analyze
flutter test                               # unit + widget test (81 test)
cd firestore-tests && npm test             # Security Rules trên emulator (33 test)
```

CI ([.github/workflows/ci.yml](.github/workflows/ci.yml)) chạy các bước trên và build APK cho mỗi push/PR.

### Đã kiểm chứng trên Android emulator (API 36) + Firebase Emulator

- Đăng ký, tạo hồ sơ, đăng nhập, đăng xuất (đăng xuất → gỡ đăng ký GPS, tắt foreground service).
- Tìm theo username, gửi / nhận / chấp nhận lời mời (realtime, badge), chặn (lời mời bị xóa, người bị chặn gửi lại → 403).
- Bật chia sẻ (giải thích trước → hộp thoại hệ thống); bạn bè đọc được, người lạ 403; tắt chia sẻ → vị trí bị xóa, bạn bè 403.
- **Chạy nền + khóa màn hình**: luồng quyền "Cho phép mọi lúc" → app ở nền / màn hình tắt (`Asleep`) vẫn gửi vị trí mới
  lên server sau mỗi lần di chuyển; foreground service `type=location` + thông báo cố định.
- Chia sẻ theo nhóm: chọn nhóm → thành viên xem được; bỏ người khỏi nhóm → tự thu hồi quyền (403).

### Đã kiểm chứng trên Firebase thật (`friendmap-33d2be`, bản APK release)

- Đăng ký, tạo hồ sơ (transaction `usernames` qua Rules thật), bật chia sẻ → `locations/{uid}` có đúng tọa độ.
- REST với token người dùng: chủ đọc được vị trí (200); người lạ đọc `locations` / `locationSharing` → 403.
- Thoát app khi chưa tạo hồ sơ rồi mở lại → vào thẳng màn "Tạo hồ sơ" (trước đây kẹt ở màn chờ vì
  Firestore không phát sự kiện khi chỉ metadata thay đổi — đã sửa bằng `includeMetadataChanges`).

### Checklist thử trên thiết bị thật (không tự động hóa được)

- [ ] 2 tài khoản trên 2 điện thoại: kết bạn, chia sẻ, thấy vị trí của nhau.
- [ ] Bật "Cập nhật khi chạy nền" → khóa màn hình **lâu** (15–30 phút, Doze) khi di chuyển thật → bạn bè thấy vị trí mới
      (đã thử trên emulator vài phút; Doze dài và các hãng máy cần thử trên máy thật).
- [ ] Tắt GPS / thu hồi quyền trong Cài đặt → app hiện cảnh báo, ngừng gửi; bạn bè thấy "vị trí cũ".
- [ ] Chế độ máy bay khi đang di chuyển → bật lại → vị trí được đồng bộ.
- [ ] Tắt chia sẻ → bạn bè thấy "Không chia sẻ vị trí với bạn"; `locations/{uid}` bị xóa.
- [ ] Bỏ chọn một người ở chế độ "Chỉ người được chọn" / hủy kết bạn / chặn → người đó mất quyền xem.
- [ ] Doze / tối ưu pin trên Xiaomi, Oppo, Samsung… ; đo pin và dữ liệu di động.
- [ ] Force-stop app → tracking dừng (giới hạn đã nêu rõ trong app).

## 5. Giới hạn & việc cần làm trước khi phát hành

- **Background location không được bảo đảm**: hệ điều hành có thể dừng app; force-stop, tắt GPS, mất mạng,
  hết pin đều làm dừng cập nhật. App luôn hiển thị thời điểm cập nhật cuối và độ chính xác.
- **Google Play**: quyền `ACCESS_BACKGROUND_LOCATION` cần khai báo + video giải trình trong Play Console.
  Nếu không muốn qua quy trình này, có thể bỏ quyền nền và chỉ dùng foreground service khi app đang mở.
- **iOS**: đã cấu hình `Info.plist`, `UIBackgroundModes`, `Podfile`, nhưng chưa được build/test (cần macOS + Xcode).
  Cần thêm APNs key vào Firebase để nhận FCM trên iOS.
- Chính sách quyền riêng tư trong app là **bản nháp** — cần rà soát pháp lý và đăng lên URL công khai.
- Chưa tích hợp crash reporting/analytics (kế hoạch giai đoạn 8 — cần cơ chế xin đồng ý).
- Cấu hình ký (signing) bản release đang dùng debug key.
