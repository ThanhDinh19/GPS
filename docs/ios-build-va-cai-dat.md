# iOS: cập nhật app khi có code mới và cài `.ipa` lên iPhone

Tài liệu này dành cho trường hợp **không có máy Mac thật**:

- Code iOS được build trong **máy ảo macOS** (VMware) chạy trên máy Windows.
- App được ký bằng **Apple ID miễn phí** và cài lên iPhone bằng **Sideloadly** trên Windows.

```
Windows: sửa code → push GitHub
        ↓
Máy ảo macOS: git pull → flutter build ios → đóng gói FMap.ipa
        ↓
Windows: chép FMap.ipa về → Sideloadly ký bằng Apple ID → cài vào iPhone qua cáp
```

## Thông số môi trường

| Mục | Giá trị |
|---|---|
| Máy ảo | VMware, macOS 15.7.9 Sequoia, chip Intel x86_64 |
| SSH vào máy ảo | `ssh nguyenngothanhdinh@192.168.237.130` |
| Xcode | 26.3 bản **Universal**, đã tải nền tảng iOS 26.2 |
| Flutter (trong máy ảo) | 3.32.8, cài ở `~/flutter` |
| Mã nguồn (trong máy ảo) | `~/GPS`, clone từ GitHub |
| Bundle ID | `com.friendmap.app` |
| Ký app | Apple ID miễn phí, qua Sideloadly trên Windows |

IP máy ảo có thể đổi. Nếu `ssh` không kết nối được, mở Terminal **trong máy ảo** và chạy `ipconfig getifaddr en0` để xem IP mới.

> Không nâng cấp macOS hay Xcode trong máy ảo khi không cần. Xcode 26.3 là bản cuối chạy được trên Sequoia, và máy ảo cần nhiều chỉnh sửa riêng (xem [mục 5](#5-xử-lý-sự-cố)).

---

## 1. Cập nhật app khi có code mới

App trên iPhone **không tự cập nhật**. Mỗi lần sửa giao diện hoặc code (thư mục `lib/`, hình ảnh, icon, package trong `pubspec.yaml`), phải build lại và cài đè.

Dữ liệu trên Firebase (vị trí, bạn bè, ảnh đại diện…) thì không cần làm gì: app luôn lấy dữ liệu mới nhất từ máy chủ.

> Mẹo: khi đang chỉnh giao diện, thử trên máy Android hoặc Android emulator ngay trên Windows (`flutter run` có hot reload). Giao diện gần như giống hệt iPhone. Khi đã ưng ý mới build bản iOS.

### Bước 1: Đẩy code lên GitHub (trên Windows)

```powershell
git add -A
git commit -m "Mô tả thay đổi"
git push
```

### Bước 2: Build trên máy ảo

1. Bật máy ảo trong VMware (không cần mở cửa sổ máy ảo, chỉ cần nó đang chạy).
2. Mở PowerShell trên Windows và SSH vào máy ảo:

   ```powershell
   ssh nguyenngothanhdinh@192.168.237.130
   ```

3. Lấy code mới và build:

   ```bash
   cd ~/GPS
   git pull
   flutter build ios --release --no-codesign
   ```

Build thành công khi thấy dòng `✓ Built build/ios/iphoneos/Runner.app`. Lần đầu mất khoảng 10–15 phút, các lần sau nhanh hơn.

### Bước 3: Đóng gói file `.ipa` (vẫn trong máy ảo)

```bash
cd ~/GPS/build/ios/iphoneos
rm -rf Payload ~/FMap.ipa
mkdir Payload
cp -R Runner.app Payload/
zip -qry ~/FMap.ipa Payload
ls -lh ~/FMap.ipa
```

File `.ipa` này **chưa được ký**. Sideloadly sẽ ký nó ở bước 5.

### Bước 4: Chép file `.ipa` về Windows

Mở **một cửa sổ PowerShell mới** trên Windows (không phải cửa sổ đang SSH):

```powershell
scp nguyenngothanhdinh@192.168.237.130:~/FMap.ipa "$env:USERPROFILE\Downloads\"
```

File nằm ở `Downloads\FMap.ipa`.

### Bước 5: Cài đè lên iPhone

Làm như [mục 2](#2-cài-ipa-lên-iphone-bằng-sideloadly), nhưng bỏ qua các bước thiết lập lần đầu trên iPhone. Lưu ý:

- **Dùng đúng Apple ID cũ và không đổi Bundle ID.** Như vậy app mới được cài đè lên app cũ, giữ nguyên đăng nhập và dữ liệu. Nếu đổi một trong hai, iPhone sẽ cài thành một app riêng.
- Mỗi lần cài lại, hạn dùng 7 ngày được tính lại từ đầu.

### Cách nhanh: build và chép file bằng một lệnh

**Tạo script một lần** (SSH vào máy ảo rồi dán cả khối):

```bash
cat > ~/build-ipa.sh <<'EOF'
#!/bin/zsh
set -e
export PATH="$HOME/flutter/bin:/opt/local/bin:/opt/local/sbin:$PATH"
export LANG=en_US.UTF-8
export SSL_CERT_FILE=/etc/ssl/cert.pem
cd ~/GPS
git pull
flutter build ios --release --no-codesign
cd build/ios/iphoneos
rm -rf Payload ~/FMap.ipa
mkdir Payload
cp -R Runner.app Payload/
zip -qry ~/FMap.ipa Payload
ls -lh ~/FMap.ipa
EOF
chmod +x ~/build-ipa.sh
```

**Từ đó về sau**, sau khi đã `git push`, chỉ cần chạy lệnh này trong PowerShell trên Windows (gộp bước 2 đến bước 4):

```powershell
ssh nguyenngothanhdinh@192.168.237.130 "~/build-ipa.sh"; if ($?) { scp nguyenngothanhdinh@192.168.237.130:~/FMap.ipa "$env:USERPROFILE\Downloads\" }
```

Sau đó cài bằng Sideloadly như bước 5. Nếu script báo lỗi, chạy lại từng bước thủ công ở trên để biết lỗi ở đâu.

---

## 2. Cài `.ipa` lên iPhone bằng Sideloadly

### Chuẩn bị trên Windows (chỉ làm một lần)

- **iTunes** tải trực tiếp từ apple.com. Không dùng bản trên Microsoft Store, vì Sideloadly không nhận được iPhone qua bản đó. Nếu Sideloadly yêu cầu thêm **iCloud**, cũng tải bản từ apple.com.
- **Sideloadly** tải từ trang chính thức `sideloadly.io`.
- Cáp USB nối iPhone với máy tính.

### Các bước cài

1. Cắm iPhone vào máy **Windows** và mở khóa màn hình. Nếu iPhone hỏi có tin cậy máy tính này không, chọn **Tin cậy** và nhập mật mã.
2. Mở Sideloadly và kiểm tra iPhone đã hiện ở ô thiết bị.
3. Kéo file `FMap.ipa` vào cửa sổ Sideloadly.
4. Ô **Apple account**: nhập email Apple ID. Bấm **Start**, rồi nhập mật khẩu và mã xác minh hai bước khi được hỏi.
5. Chờ đến khi Sideloadly báo **Done**.

### Thiết lập trên iPhone (chỉ lần cài đầu tiên)

1. **Bật Chế độ nhà phát triển:** Cài đặt → Quyền riêng tư & Bảo mật → **Chế độ nhà phát triển** → bật. iPhone sẽ khởi động lại; sau khi mở máy, chọn **Bật** để xác nhận.
2. **Tin cậy nhà phát triển:** Cài đặt → Cài đặt chung → **Quản lý VPN & Thiết bị** → chọn Apple ID của bạn → **Tin cậy**.
3. Mở app FMap. Khi app xin quyền vị trí, chọn **Luôn cho phép** để chia sẻ vị trí cả khi app chạy nền.

### Ký lại sau mỗi 7 ngày

App ký bằng Apple ID miễn phí chỉ dùng được **7 ngày**. Hết hạn thì app không mở được, nhưng dữ liệu trong app vẫn còn.

Để dùng tiếp: cắm iPhone vào Windows và cài lại **cùng file `.ipa`** bằng Sideloadly như trên. Không cần build lại, trừ khi có code mới.

### Giới hạn của Apple ID miễn phí

| Giới hạn | Ảnh hưởng |
|---|---|
| App hết hạn sau 7 ngày | Phải ký lại định kỳ |
| Không có thông báo đẩy (push) | App vẫn chạy bình thường, chỉ không nhận thông báo |
| Tối đa 3 app tự cài cùng lúc trên một iPhone | Muốn cài app thứ 4 phải xóa bớt một app tự cài khác |
| Tối đa 10 App ID mới mỗi 7 ngày | Tránh đổi Bundle ID liên tục |
| Mỗi Bundle ID chỉ một Apple ID dùng được | Người khác cài phải đổi Bundle ID (xem mục 3) |

Sideloadly là phần mềm bên thứ ba và sẽ hỏi mật khẩu Apple ID. Nếu ngại, dùng một **Apple ID phụ** chỉ để ký app.

---

## 3. Cho bạn bè cài app

Gửi file `.ipa` qua Zalo **không** giúp bạn bè cài thẳng như APK trên Android, vì:

- iPhone không có cách cài app từ file `.ipa` mở trong Zalo hay ứng dụng Tệp.
- App ký bằng Apple ID miễn phí chỉ chạy được trên iPhone đã đăng ký khi ký.

Có hai cách:

1. **Miễn phí:** gửi file `FMap.ipa` (bản chưa ký, từ bước 3) tới **máy tính** của bạn bè. Mỗi người tự cài bằng Sideloadly với **Apple ID của họ**, theo [mục 2](#2-cài-ipa-lên-iphone-bằng-sideloadly).
   - Họ có thể bị báo lỗi vì Bundle ID `com.friendmap.app` đã thuộc Apple ID của bạn. Khi đó vào **Advanced Options** trong Sideloadly và đổi Bundle ID, ví dụ `com.friendmap.app.tenban`.
   - App thường vẫn chạy. Nếu đăng nhập hoặc tải dữ liệu bị lỗi, có thể phải đăng ký Bundle ID mới trong Firebase.
2. **Trả phí (Apple Developer Program, 99 USD/năm):** đưa app lên **TestFlight** và gửi **đường link** qua Zalo.
   - Bạn bè cài app TestFlight từ App Store rồi bấm link là cài được, không cần máy tính hay cáp.
   - Mỗi bản dùng được 90 ngày, tối đa 10.000 người, có thông báo đẩy.
   - Bản đầu tiên gửi cho người ngoài phải chờ Apple duyệt bản thử nghiệm, thường khoảng một ngày.

> Không nên dùng các dịch vụ "ký IPA giá rẻ" trên mạng. Họ thường dùng chứng chỉ doanh nghiệp đi mượn, hay bị Apple thu hồi nên app ngừng chạy bất ngờ, và có rủi ro lộ dữ liệu.

---

## 4. Cài trực tiếp từ Xcode trong máy ảo (cách khác)

Có thể cắm iPhone thẳng vào máy ảo thay vì dùng Sideloadly. Cách này kém ổn định hơn vì phải chuyển USB vào máy ảo.

1. Cắm iPhone vào máy tính, rồi trong VMware chọn **VM → Removable Devices → Apple iPhone → Connect**.
2. Trong máy ảo, mở Xcode → **Settings → Accounts** → thêm Apple ID.
3. Mở `~/GPS/ios/Runner.xcworkspace` → chọn target **Runner** → tab **Signing & Capabilities** → **Team** chọn *Personal Team* của bạn.
4. Chạy:

   ```bash
   cd ~/GPS && flutter run --release
   ```

---

## 5. Xử lý sự cố

Máy ảo macOS này có danh sách Certificate Transparency (CT) đã cũ, nên từ chối nhiều chứng chỉ HTTPS hợp lệ. Phần lớn lỗi dưới đây bắt nguồn từ đó và đã có cách xử lý.

| Lỗi | Nguyên nhân | Cách xử lý |
|---|---|---|
| `ssh` không kết nối được hoặc bị timeout | Máy ảo chưa bật, hoặc IP đã đổi | Bật máy ảo. Xem IP bằng `ipconfig getifaddr en0` trong Terminal của máy ảo. |
| `Operation not permitted` khi xem `~/Downloads` qua ssh | macOS chặn quyền truy cập ổ đĩa của phiên SSH | Trong máy ảo: System Settings → General → Sharing → Remote Login → nút (i) → bật **Allow full disk access for remote users**, rồi ssh lại. |
| `git pull` báo *Your local changes would be overwritten* | Lần build trước tự sửa vài file trong `ios/` | `git stash` rồi `git pull` lại. |
| Flutter báo `Got TLS error` hoặc `CERTIFICATE_VERIFY_FAILED` | Wrapper của `dart` bị mất (thường sau khi nâng cấp hoặc tải lại Flutter) | Tạo lại wrapper theo hướng dẫn ngay dưới bảng. |
| `pod install` báo `unable to get local issuer certificate` | Ruby không tìm thấy bộ chứng chỉ | `export SSL_CERT_FILE=/etc/ssl/cert.pem`. Biến này đã có trong `~/.zshrc`, nên kiểm tra lại file đó. |
| `No such file … Flutter.xcframework` khi chạy `pod install` | Chưa tải engine Flutter cho iOS | `flutter precache --ios`, rồi build lại. |
| `Cannot find type 'FlutterSceneLifeCycleDelegate'` | Lỗi của firebase_auth 7.0.1 khi dùng với Flutter 3.32 | Vá lại bằng lệnh ngay dưới bảng. Phải vá lại sau mỗi lần xóa pub cache hoặc đổi phiên bản firebase_auth. |
| `iOS 26.2 is not installed`, hoặc `xcodebuild -downloadPlatform iOS` báo *No matching downloadable* | Profile CT cho tên miền Apple bị gỡ | System Settings → General → Device Management: kiểm tra còn profile **Apple CT exceptions (dev VM)**. Nếu mất, bấm đúp `~/Downloads/ct-apple.mobileconfig` trong Finder để cài lại, rồi chạy `xcodebuild -downloadPlatform iOS`. |
| Sideloadly báo lỗi về Bundle ID hoặc App ID | Bundle ID đã thuộc Apple ID khác, hoặc vượt giới hạn 10 App ID trong 7 ngày | Đổi Bundle ID trong Advanced Options, hoặc chờ hết 7 ngày. |
| Sideloadly báo đã đạt số app tối đa | Đã có 3 app tự cài trên iPhone | Xóa bớt một app tự cài khác. |

**Tạo lại wrapper `dart`** (chỉ làm khi lệnh `file` báo `Mach-O`, nghĩa là wrapper đã mất):

```bash
cd ~/flutter/bin/cache/dart-sdk/bin
file dart
mv dart dart.real
printf '#!/bin/sh\nexec "$(dirname "$0")/dart.real" --root-certs-file=/etc/ssl/cert.pem "$@"\n' > dart
chmod +x dart
flutter --version
```

**Vá firebase_auth 7.0.1:**

```bash
F=~/.pub-cache/hosted/pub.dev/firebase_auth-7.0.1/ios/firebase_auth/Sources/firebase_auth/FLTFirebaseAuthPlugin.swift
sed -i.bak '/extension FLTFirebaseAuthPlugin: FlutterSceneLifeCycleDelegate/s|^|//|' "$F"
```

---

## 6. Việc nên làm về lâu dài

- **Nâng Flutter lên 3.44 trở lên** trên cả Windows và máy ảo. Khi đó dùng được firebase_auth 7.1+ và không cần vá firebase_auth nữa.
- **Đăng ký Apple Developer Program** nếu muốn dùng lâu dài hoặc chia sẻ cho nhiều người. Lợi ích:
  - Ký app dùng được 1 năm thay vì 7 ngày.
  - Phát hành qua TestFlight hoặc App Store.
  - Có thông báo đẩy, sau khi tải APNs key lên Firebase (Project settings → Cloud Messaging).
