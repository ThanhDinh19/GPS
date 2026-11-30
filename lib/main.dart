import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/config/emulator_firebase_options.dart';
import 'core/constants/app_constants.dart';
import 'core/utils/logger.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(options: _firebaseOptions());
    if (AppConstants.useEmulator) await _connectEmulators();
    await FirebaseAuth.instance.setLanguageCode('vi');
  } catch (e, st) {
    AppLogger.error('Main', 'Khởi tạo Firebase thất bại', e, st);
    runApp(_SetupErrorApp(error: e));
    return;
  }

  final prefs = await SharedPreferences.getInstance();
  runApp(FriendMapApp(prefs: prefs));
}

FirebaseOptions _firebaseOptions() {
  try {
    return DefaultFirebaseOptions.currentPlatform;
  } on UnsupportedError {
    if (AppConstants.useEmulator) return emulatorFirebaseOptions;
    rethrow;
  }
}

/// Môi trường dev/test: Auth, Firestore, Storage chạy trên Firebase Emulator.
Future<void> _connectEmulators() async {
  const host = AppConstants.emulatorHost;
  AppLogger.info('Main', 'Kết nối Firebase Emulator tại $host');
  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
  await FirebaseStorage.instance.useStorageEmulator(host, 9199);
}

/// Hiển thị hướng dẫn khi chưa cấu hình Firebase (thay vì màn hình trắng/crash).
class _SetupErrorApp extends StatelessWidget {
  const _SetupErrorApp({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.build_circle_outlined, size: 56),
                const SizedBox(height: 16),
                const Text('Chưa cấu hình Firebase',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                const Text(
                  '1. Tạo Firebase project và bật Authentication (Email/Password), Firestore, Storage.\n'
                  '2. Chạy: dart pub global activate flutterfire_cli\n'
                  '3. Chạy: flutterfire configure\n'
                  '4. Chạy lại ứng dụng.\n\n'
                  'Hoặc dùng Firebase Emulator: flutter run --dart-define=USE_EMULATOR=true',
                ),
                const SizedBox(height: 16),
                Text('Chi tiết: $error', style: const TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
