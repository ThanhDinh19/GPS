# Ghi chú & Phân quyền tab

Tài liệu này mô tả tính năng **Ghi chú** và cơ chế **phân quyền tab** (admin).

## 1. Tab "Ghi chú"

- Ghi chú nhanh **riêng tư cho từng tài khoản** — chỉ bạn thấy và sửa ghi chú của mình.
- Lưu ở Firestore: `notes/{uid}/items/{noteId}` với các trường `text`, `createdAt`, `updatedAt`.
- Thêm bằng nút **+ Ghi chú**, mở để sửa, **tự lưu khi nhấn quay lại**; vuốt sang trái trong danh sách để xóa.
- Dòng đầu tiên được dùng làm tiêu đề hiển thị.

## 2. Tài khoản admin

- Admin được xác định bằng **email**, đặt trong [lib/core/constants/app_constants.dart](../lib/core/constants/app_constants.dart):

  ```dart
  static const adminEmail = 'admin@gmail.com';
  ```

- **Tạo tài khoản admin (làm một lần):** mở app → **Đăng ký** → đăng ký bằng
  `admin@gmail.com` với mật khẩu bạn muốn (ví dụ `@@123123`), rồi tạo hồ sơ như bình thường.
  Từ đó đăng nhập bằng email này sẽ có quyền admin.
  - Email là duy nhất trong Firebase Auth nên chỉ một tài khoản giữ được email admin. Hãy đăng ký nó trước.
  - Muốn đổi sang email/tài khoản admin khác: sửa `adminEmail` rồi build lại, và cập nhật luôn trong `firestore.rules` (xem mục 4).

- Admin **luôn thấy tất cả tab** và có thêm mục **Cài đặt › Phân quyền**.

## 3. Phân quyền tab

- Vào **Cài đặt › Phân quyền** (chỉ admin thấy). Màn hình liệt kê mọi tài khoản.
- Với mỗi người có hai nhóm:
  - **Tab dưới:** bật/tắt **Bản đồ**, **Bạn bè**, **Ghi chú**. Tab **Cài đặt** luôn hiển thị (để còn vào xem hồ sơ, đăng xuất) nên không phân quyền được.
  - **Mục trong Cài đặt:** bật/tắt **Chia sẻ vị trí**, **Người dùng đã chặn**, **Quyền riêng tư & Điều khoản**.
- Quyền lưu ở `users/{uid}.allowedTabs` (ví dụ `['map','notes']`) và `users/{uid}.allowedSettings` (ví dụ `['sharing','privacy']`).
  - Tài khoản **chưa được phân quyền** (field chưa có) **mặc định thấy tất cả**.
  - Thay đổi có hiệu lực **ngay lập tức, realtime**.
- Người dùng bị chặn truy cập cả ở giao diện (ẩn tab/mục) lẫn ở router (gõ link trực tiếp như `/settings/sharing` cũng bị chuyển hướng). Riêng `/privacy` vẫn mở trực tiếp được (trang chính sách công khai), nhưng mục này sẽ bị ẩn khỏi màn Cài đặt nếu không được cấp.

## 4. Triển khai Security Rules (bắt buộc)

Tính năng Ghi chú và Phân quyền cần **rules mới** trong [firestore.rules](../firestore.rules).
Phải deploy lên Firebase thì backend thật mới cho phép:

- Bằng CLI: `firebase deploy --only firestore:rules`
- Hoặc Firebase Console → **Firestore Database → Rules** → dán nội dung `firestore.rules` → **Publish**.

Rules đã thêm:

- `notes/{uid}/items/{noteId}`: chỉ chủ sở hữu đọc/ghi; giới hạn `text` ≤ 10.000 ký tự.
- `users/{uid}` update: admin (`request.auth.token.email == 'admin@gmail.com'`) được đặt `allowedTabs`
  (chỉ gồm `['map','friends','notes']`) hoặc `allowedSettings` (chỉ gồm `['sharing','blocked','privacy']`);
  không mượn nhánh này sửa field khác.

> Nếu đổi `adminEmail` trong app, nhớ sửa luôn email trong `firestore.rules` cho khớp, rồi deploy lại.

Bộ test rules: `firestore-tests/rules.test.mjs` (mục `notes` và `phân quyền tab`).
Chạy: `cd firestore-tests && npm test` (cần Firestore Emulator).
