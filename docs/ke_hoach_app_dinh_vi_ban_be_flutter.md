# Kế hoạch xây dựng ứng dụng chia sẻ vị trí bạn bè (Flutter/Dart)

## 1. Tổng quan dự án

**Tên dự án tạm thời:** FriendMap\
**Mục tiêu:** Xây dựng ứng dụng mobile cho phép người dùng đăng ký, kết
bạn và chia sẻ vị trí với những người được chấp thuận. Vị trí có thể cập
nhật khi ứng dụng chạy nền hoặc màn hình khóa, trong giới hạn quyền và
chính sách của Android/iOS.

### Phạm vi MVP (phiên bản đầu tiên)

-   Đăng ký, đăng nhập, đăng xuất.
-   Hồ sơ người dùng cơ bản.
-   Tìm kiếm người dùng và kết bạn (gửi/nhận/chấp nhận/từ chối/hủy).
-   Bản đồ hiển thị vị trí của mình và bạn bè được phép xem.
-   Bật/tắt chia sẻ vị trí; tùy chọn chia sẻ theo nhóm bạn hoặc từng
    người.
-   Cập nhật vị trí khi app mở, chạy nền và khóa màn hình trên thiết bị
    hỗ trợ.
-   Hiển thị thời điểm cập nhật cuối, độ chính xác ước tính và trạng
    thái chia sẻ.
-   Quyền riêng tư, kiểm soát quyền xem, xóa tài khoản và dữ liệu.
-   Thông báo lời mời kết bạn và các thay đổi quan hệ.

**Không đưa vào MVP (để làm sau):** lịch sử hành trình dài hạn, SOS,
geofence nâng cao, chat, điểm đến/ETA, nhóm lớn, phân tích hành vi,
tracking sau force-stop.

## 2. Công nghệ và kiến trúc đề xuất

  -----------------------------------------------------------------------
  Thành phần                          Công nghệ / lựa chọn
  ----------------------------------- -----------------------------------
  Mobile                              Flutter + Dart

  Backend                             Firebase

  Đăng nhập                           Firebase Authentication

  Database                            Cloud Firestore

  Push notifications                  Firebase Cloud Messaging (FCM)

  Bản đồ                              Google Maps Flutter (kiểm tra giá
                                      và điều khoản trước khi phát hành)

  GPS khi foreground                  `geolocator` hoặc `location` (chọn
                                      một, kiểm tra hỗ trợ và phiên bản)

  Background tracking                 Plugin background location phù hợp
                                      hoặc native Android/iOS khi cần

  Local storage                       SharedPreferences/Hive/SQLite cho
                                      cấu hình và hàng đợi offline

  Security                            Firestore Security Rules; kiểm tra
                                      quyền truy cập server-side

  Quản lý mã nguồn                    Git + GitHub/GitLab

  Kiểm thử                            Unit, widget, integration và kiểm
                                      thử trên thiết bị thật
  -----------------------------------------------------------------------

> Background location không thể được bảo đảm hoạt động liên tục trên mọi
> thiết bị/trạng thái. Android/iOS có thể giới hạn hoặc dừng tiến trình;
> force-stop, tắt quyền, tắt GPS, hết pin hoặc mất mạng sẽ ảnh hưởng. UX
> phải minh bạch, có trạng thái "vị trí cập nhật lần cuối".

## 3. Kiến trúc tổng quát

``` text
Flutter App
 ├─ UI: Auth / Map / Friends / Profile / Settings
 ├─ Feature & state management
 ├─ Services
 │   ├─ Auth
 │   ├─ Friends
 │   ├─ Location permissions
 │   ├─ Location tracking (foreground/background)
 │   ├─ Map
 │   └─ Notifications
 ├─ Repositories
 └─ Local cache / offline queue
       │
       ▼
Firebase
 ├─ Firebase Authentication
 ├─ Cloud Firestore
 ├─ Firebase Cloud Messaging
 ├─ Security Rules
 └─ Cloud Functions (nếu cần: thông báo, cleanup, tác vụ server)
```

## 4. Cấu trúc thư mục Flutter gợi ý

``` text
lib/
├── main.dart
├── app/
│   ├── app.dart
│   ├── router.dart
│   └── theme/
├── core/
│   ├── constants/
│   ├── utils/
│   ├── errors/
│   └── services/
├── data/
│   ├── models/
│   ├── repositories/
│   └── firebase/
├── features/
│   ├── auth/
│   │   ├── data/
│   │   ├── domain/
│   │   └── presentation/
│   ├── profile/
│   ├── friends/
│   ├── map/
│   ├── location_sharing/
│   ├── notifications/
│   └── settings/
└── shared/
    ├── widgets/
    └── extensions/
```

Chọn state management (ví dụ Provider, Riverpod hoặc Bloc) ngay đầu dự
án để tránh trộn logic vào UI. Nếu đã quen Provider, có thể tiếp tục
dùng Provider.

## 5. Database sơ bộ (Firestore)

### `users/{uid}`

``` json
{
  "uid": "uid",
  "username": "username",
  "displayName": "Tên hiển thị",
  "photoUrl": null,
  "createdAt": "timestamp",
  "lastSeenAt": "timestamp"
}
```

### `friendRequests/{requestId}`

``` json
{
  "fromUid": "uid_A",
  "toUid": "uid_B",
  "status": "pending",
  "createdAt": "timestamp",
  "updatedAt": "timestamp"
}
```

### `friendships/{friendshipId}`

``` json
{
  "members": ["uid_A", "uid_B"],
  "status": "accepted",
  "createdAt": "timestamp"
}
```

### `locations/{uid}` (chỉ lưu vị trí mới nhất)

``` json
{
  "latitude": 10.0,
  "longitude": 106.0,
  "accuracy": 15.0,
  "updatedAt": "timestamp",
  "sharingEnabled": true
}
```

### `locationSharing/{uid}`

``` json
{
  "sharingEnabled": true,
  "allowedViewerUids": ["uid_B"],
  "updatedAt": "timestamp"
}
```

**Lưu ý bảo mật:** dữ liệu vị trí nhạy cảm. Security Rules phải xác minh
người xem là bạn đã được chấp nhận và chủ vị trí đã cho phép xem. Không
cho phép client tự ý đọc toàn bộ collection locations. Cần cân nhắc kiểm
soát truy cập bằng server-side logic, tránh chỉ dựa vào việc UI ẩn dữ
liệu. Định nghĩa rõ retention; không lưu lịch sử nếu MVP không cần.

## 6. Lộ trình theo giai đoạn

### Giai đoạn 0 --- Chuẩn bị & xác định yêu cầu (1--2 ngày)

-   [ ] Chốt MVP, nền tảng ưu tiên (Android trước; iOS sau).
-   [ ] Xác định use case, flow, quyền riêng tư và trạng thái tracking.
-   [ ] Vẽ wireframe màn hình.
-   [ ] Tạo repo Git, README, quy tắc branch/commit.
-   [ ] Chốt package, state management, cấu trúc code.

**Đầu ra:** scope, wireframe, repository, checklist kỹ thuật.

### Giai đoạn 1 --- Khởi tạo Flutter & Firebase (1--3 ngày)

-   [ ] Tạo Flutter project, cấu hình Android/iOS.
-   [ ] Tạo Firebase project và đăng ký app.
-   [ ] Cấu hình Firebase Authentication.
-   [ ] Cấu hình Firestore.
-   [ ] Cấu hình FCM (cơ bản).
-   [ ] Tạo dev/test environment, bảo vệ secrets và API keys.
-   [ ] Tạo model, repository, error handling và logging.

**Đầu ra:** app chạy trên thiết bị thật, kết nối Firebase.

### Giai đoạn 2 --- Authentication & hồ sơ (2--4 ngày)

-   [ ] Màn hình đăng ký.
-   [ ] Đăng nhập, đăng xuất.
-   [ ] Quên mật khẩu.
-   [ ] Tạo username duy nhất.
-   [ ] Hồ sơ: tên hiển thị, avatar.
-   [ ] Kiểm tra validation và lỗi mạng.
-   [ ] Auth state, route khi đăng nhập/chưa đăng nhập.

**Đầu ra:** người dùng có thể tạo tài khoản và quản lý hồ sơ cơ bản.

### Giai đoạn 3 --- Kết bạn (3--5 ngày)

-   [ ] Tìm người theo username.
-   [ ] Gửi lời mời.
-   [ ] Danh sách lời mời đến/đi.
-   [ ] Chấp nhận/từ chối.
-   [ ] Hủy lời mời.
-   [ ] Hủy kết bạn.
-   [ ] Chặn người dùng (khuyến nghị có ngay MVP).
-   [ ] Xử lý duplicate request, self-request và race conditions.
-   [ ] FCM thông báo lời mời/kết quả.

**Đầu ra:** quan hệ bạn bè hoàn chỉnh và được bảo vệ bằng rules.

### Giai đoạn 4 --- Map & định vị foreground (3--5 ngày)

-   [ ] Tích hợp Google Maps.
-   [ ] Cấu hình API key và giới hạn key theo app.
-   [ ] Hiển thị bản đồ, vị trí hiện tại.
-   [ ] Xin quyền foreground theo đúng thời điểm.
-   [ ] Kiểm tra GPS/service có bật.
-   [ ] Hiển thị trạng thái permission denied/denied forever.
-   [ ] Hiển thị accuracy và timestamp.
-   [ ] Xử lý người dùng từ chối quyền, mở Settings khi cần.
-   [ ] Marker, camera, loading và lỗi.

**Đầu ra:** bản đồ hiển thị vị trí người dùng khi app mở.

### Giai đoạn 5 --- Chia sẻ vị trí & realtime (3--5 ngày)

-   [ ] UI bật/tắt sharing.
-   [ ] Chọn bạn bè được xem (hoặc lựa chọn đơn giản "bạn bè được chấp
    nhận" trong bản đầu).
-   [ ] Lấy location stream khi foreground.
-   [ ] Gửi vị trí mới lên Firestore theo ngưỡng thời gian/khoảng cách.
-   [ ] Lắng nghe vị trí bạn bè được phép xem.
-   [ ] Marker cập nhật realtime.
-   [ ] Hiển thị "đang cập nhật", "cập nhật X phút trước", "không có dữ
    liệu".
-   [ ] Dừng upload khi sharing tắt.
-   [ ] Security Rules và test truy cập trái phép.

**Đầu ra:** hai tài khoản trên hai thiết bị có thể chia sẻ và xem vị trí
nhau.

### Giai đoạn 6 --- Background location (5--10 ngày hoặc hơn; giai đoạn rủi ro kỹ thuật)

-   [ ] Chọn và kiểm tra plugin background location trên Flutter phiên
    bản dự án.
-   [ ] Android: khai báo permission phù hợp, foreground service type
    location, notification channel.
-   [ ] Android: xây dựng flow xin quyền nền theo chính sách hệ điều
    hành; giải thích trước khi chuyển Settings.
-   [ ] Android: test khi app background, màn hình khóa, Doze/battery
    optimization và các hãng thiết bị.
-   [ ] iOS: usage descriptions, Background Modes/Location updates và
    flow quyền Always phù hợp.
-   [ ] iOS: test khi app background, khóa màn hình, hệ thống
    suspend/terminate.
-   [ ] Lưu hàng đợi vị trí offline và đồng bộ lại khi có mạng.
-   [ ] Chống gửi quá dày; điều chỉnh theo di chuyển/đứng yên.
-   [ ] Kiểm tra notification trạng thái tracking.
-   [ ] Không hứa tracking sau force-stop/force-kill.
-   [ ] Đo pin, dữ liệu di động và độ trễ.

**Đầu ra:** background tracking khả dụng trong các trạng thái hệ điều
hành cho phép, có UX rõ ràng khi tracking gián đoạn.

### Giai đoạn 7 --- Quyền riêng tư & hoàn thiện (3--5 ngày)

-   [ ] Màn hình quản lý chia sẻ.
-   [ ] Chia sẻ theo từng người hoặc nhóm (nếu scope).
-   [ ] Chỉ dẫn quyền location trong app.
-   [ ] Hiển thị trạng thái chia sẻ rõ ràng.
-   [ ] Chặn, bỏ kết bạn, revoke quyền xem.
-   [ ] Xóa dữ liệu vị trí khi tắt chia sẻ theo policy.
-   [ ] Xóa tài khoản và dữ liệu.
-   [ ] Privacy Policy, Terms, giải thích sử dụng vị trí.
-   [ ] Kiểm tra Firestore Rules bằng test cases.
-   [ ] Kiểm tra abuse: người lạ, request giả, quyền đã thu hồi.

**Đầu ra:** app có quyền riêng tư, bảo mật và luồng xóa dữ liệu cơ bản.

### Giai đoạn 8 --- QA & phát hành beta (4--7 ngày)

-   [ ] Unit tests cho models, repositories, permission state.
-   [ ] Widget tests cho auth, friends, sharing settings.
-   [ ] Integration test trên 2+ thiết bị thật.
-   [ ] Test Android nhiều phiên bản và hãng điện thoại.
-   [ ] Test iOS trên thiết bị thật nếu hỗ trợ iOS.
-   [ ] Test GPS tắt, quyền bị thu hồi, mạng yếu/mất, app bị đóng, hết
    pin.
-   [ ] Test Firestore Rules.
-   [ ] Crash reporting/analytics (có consent và giảm dữ liệu nhạy cảm).
-   [ ] Build release, internal/beta distribution.
-   [ ] Chuẩn bị store listing, ảnh, privacy disclosures.

**Đầu ra:** beta test được bởi nhóm nhỏ, bug được ghi nhận và xử lý.

## 7. Ước tính thời gian

Ước tính cho một người làm ngoài giờ hoặc tự phát triển, có kinh nghiệm
Flutter cơ bản--khá. Thời gian thực tế phụ thuộc background tracking,
test thiết bị và mức độ hoàn thiện.

  Giai đoạn                                   Ước tính
  ------------------------ ---------------------------
  Chuẩn bị & thiết kế                        1--2 ngày
  Setup Flutter/Firebase                     1--3 ngày
  Authentication/profile                     2--4 ngày
  Friends                                    3--5 ngày
  Map/foreground GPS                         3--5 ngày
  Realtime sharing                           3--5 ngày
  Background tracking                      5--10+ ngày
  Privacy/QA/beta                           7--12 ngày
  **Tổng dự kiến**           **25--46+ ngày làm việc**

Có thể làm prototype đơn giản trong khoảng 1--2 tuần nếu chỉ có login,
map và chia sẻ vị trí foreground. MVP background tracking đáng tin cậy
cần thêm thời gian test thực tế.

## 8. Quy tắc cập nhật vị trí (đề xuất ban đầu)

-   Khi di chuyển: thử cập nhật mỗi 15--30 giây hoặc theo khoảng cách.
-   Khi đứng yên: giảm tần suất, ví dụ 1--3 phút.
-   Không gửi khi sharing disabled.
-   Gửi `accuracy` và `updatedAt` kèm tọa độ.
-   Bỏ qua/đánh dấu vị trí có accuracy kém.
-   Lưu offline queue khi mất mạng; đồng bộ sau.
-   Tránh ghi Firestore liên tục để giảm chi phí và hao pin.
-   Đây là tham số thử nghiệm; hệ điều hành có thể không cung cấp vị trí
    đúng lịch.

## 9. Checklist quyền vị trí

### Android

-   [ ] Foreground location permission.
-   [ ] Background location permission khi chức năng yêu cầu.
-   [ ] Foreground service và service type location (nếu dùng).
-   [ ] Notification permission/channel phù hợp phiên bản Android.
-   [ ] Rationale trước khi xin quyền nền.
-   [ ] Flow chuyển Settings cho quyền "Allow all the time".
-   [ ] Kiểm tra GPS/service và permission bị thu hồi.
-   [ ] Đánh giá yêu cầu Google Play về background location và khai báo.

### iOS

-   [ ] Usage description cho location.
-   [ ] Chọn quyền When In Use / Always phù hợp chức năng.
-   [ ] Background Modes → Location updates nếu cần.
-   [ ] Flow giải thích trước khi xin Always.
-   [ ] Test khi app background/lock, quyền bị thu hồi và hệ thống hạn
    chế.
-   [ ] App Store privacy disclosures và chính sách.

## 10. Tiêu chí hoàn thành MVP

MVP được xem là đạt khi: - \[ \] Hai người dùng đăng ký và đăng nhập
trên hai thiết bị. - \[ \] Tìm và kết bạn được; chỉ quan hệ accepted mới
được chia sẻ. - \[ \] Người dùng bật/tắt chia sẻ vị trí rõ ràng. - \[ \]
Người được cấp quyền xem vị trí mới nhất trên map. - \[ \] Vị trí cập
nhật khi app foreground. - \[ \] Background/lock-screen tracking hoạt
động trên thiết bị thử nghiệm trong điều kiện hỗ trợ. - \[ \] Có
timestamp và trạng thái stale/offline. - \[ \] Người dùng revoke quyền
thì app ngừng chia sẻ và hướng dẫn. - \[ \] Người ngoài không đọc được
vị trí trong kiểm thử Security Rules. - \[ \] Có thể bỏ kết
bạn/chặn/revoke viewer access. - \[ \] Không ghi hoặc chia sẻ vị trí khi
người dùng tắt sharing. - \[ \] Có privacy policy và quy trình xóa tài
khoản/dữ liệu.

## 11. Rủi ro và cách giảm thiểu

  -----------------------------------------------------------------------
  Rủi ro                              Giảm thiểu
  ----------------------------------- -----------------------------------
  OS hạn chế background               Dùng API/plugin đúng nền tảng, giải
                                      thích quyền, test thiết bị thật

  Force-stop dừng tracking            Nêu rõ giới hạn; không quảng cáo
                                      tracking tuyệt đối

  Hao pin                             Adaptive tracking, giảm tần suất
                                      khi đứng yên

  Mất mạng                            Local queue, timestamp, trạng thái
                                      offline

  GPS thiếu chính xác                 Hiển thị accuracy; không giả vờ là
                                      vị trí realtime chính xác

  Lộ vị trí                           Security Rules chặt, chỉ viewer
                                      được phép, không public collection

  Chi phí Firestore                   Giảm write/read, chỉ cập nhật khi
                                      có thay đổi đáng kể

  Người dùng không cấp quyền          App vẫn dùng được phần không cần
                                      GPS; hướng dẫn thay vì ép

  Store từ chối                       Chỉ xin background khi cần, minh
                                      bạch, khai báo đúng policy
  -----------------------------------------------------------------------

## 12. Các bước bắt đầu ngay

1.  Tạo Flutter project và Git repository.
2.  Chốt Android-first cho prototype; lên kế hoạch iOS song song hoặc
    sau khi luồng Android ổn.
3.  Tạo Firebase project, Authentication và Firestore.
4.  Làm đăng ký/đăng nhập.
5.  Làm friend requests và accepted friendship.
6.  Tích hợp map, foreground location.
7.  Xây sharing toggle và realtime.
8.  Sau khi MVP foreground chạy ổn, tập trung background location trên
    thiết bị thật.
9.  Hoàn thiện Security Rules, privacy controls và QA.
10. Beta với nhóm nhỏ trước khi phát hành công khai.

------------------------------------------------------------------------

**Thứ tự ưu tiên:** Authentication → Friends → Map → Foreground GPS →
Realtime Sharing → Background Tracking → Privacy/Security → QA/Beta.

Background tracking là phần rủi ro nhất, nên tạo prototype kỹ thuật sớm
để kiểm chứng trên điện thoại thật trước khi đầu tư quá nhiều vào giao
diện và tính năng phụ.
