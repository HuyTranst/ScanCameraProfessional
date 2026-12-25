import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scan_camera_pro/core/database/app_database.dart';
import 'package:scan_camera_pro/core/scanner/scan_engine.dart';
import 'package:scan_camera_pro/core/security/crypto_vault.dart';
import 'package:scan_camera_pro/core/state/app_state.dart';
import 'package:scan_camera_pro/main.dart';

void main() {
  testWidgets('App renders Dashboard with SCAN ALL and SET PASS buttons', (tester) async {
    final vault = CryptoVault();
    final db = AppDatabase(vault);
    final state = AppState(vault: vault, db: db, scanEngine: ScanEngine());

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const ScanCameraProApp(),
      ),
    );
    await tester.pump();

    expect(find.text('SCAN ALL'), findsOneWidget);
    expect(find.text('SET PASS'), findsWidgets);
    expect(find.byIcon(Icons.radar_rounded), findsWidgets);
  });
}
