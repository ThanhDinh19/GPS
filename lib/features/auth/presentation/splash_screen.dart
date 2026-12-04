import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../application/session_controller.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final error = session.profileError;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.sticky_note_2_rounded, size: 72, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 24),
              if (error == null)
                const CircularProgressIndicator()
              else ...[
                Text(describeError(error), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: session.signOut, child: const Text('Đăng xuất')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
