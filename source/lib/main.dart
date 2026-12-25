import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/database/app_database.dart';
import 'core/scanner/scan_engine.dart';
import 'core/security/crypto_vault.dart';
import 'core/state/app_state.dart';
import 'core/theme/app_theme.dart';
import 'ui/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final vault = CryptoVault();
  final db = AppDatabase(vault);
  final scanEngine = ScanEngine();
  final appState = AppState(vault: vault, db: db, scanEngine: scanEngine);
  await appState.initialize();

  runApp(
    ChangeNotifierProvider.value(
      value: appState,
      child: const ScanCameraProApp(),
    ),
  );
}

class ScanCameraProApp extends StatelessWidget {
  const ScanCameraProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SCAN CAMERA PROFESSIONAL',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const HomeShell(),
    );
  }
}
