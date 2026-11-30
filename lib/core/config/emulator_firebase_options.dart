import 'package:firebase_core/firebase_core.dart';

/// Cấu hình giả cho dự án demo của Firebase Emulator (`demo-friendmap`).
/// Project ID bắt đầu bằng `demo-` khiến Emulator không bao giờ gọi tới dịch vụ thật.
/// Chỉ dùng khi chạy với `--dart-define=USE_EMULATOR=true` và chưa chạy `flutterfire configure`.
const emulatorFirebaseOptions = FirebaseOptions(
  apiKey: 'demo-api-key',
  appId: '1:000000000000:android:0000000000000000',
  messagingSenderId: '000000000000',
  projectId: 'demo-friendmap',
  storageBucket: 'demo-friendmap.appspot.com',
);
