// Integration test skeleton. Runs the real app on an Android emulator against the
// LOCAL Firebase emulators, so no real project, data or keys are touched.
//
//   firebase emulators:start --only auth,firestore,storage --project demo-balaynimo
//   flutter test integration_test/app_test.dart --dart-define=USE_EMULATORS=true
//
// 10.0.2.2 is how the Android emulator reaches the host machine. On a physical device
// use the host's LAN IP via --dart-define=EMULATOR_HOST=192.168.x.x.
//
// Only a smoke test is written here. The full end-to-end journeys are listed in
// docs/TEST_PLAN.md (section "System tests") and are meant to be added one by one;
// each needs seeded emulator data (see rules_test/rules.test.js for seed helpers).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:balaynimo/app.dart';
import 'package:balaynimo/core/l10n/app_strings.dart';
import 'package:balaynimo/firebase_options.dart';

const _host = String.fromEnvironment('EMULATOR_HOST', defaultValue: '10.0.2.2');

Future<void> _bootEmulators() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await FirebaseAuth.instance.useAuthEmulator(_host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(_host, 8080);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_bootEmulators);

  testWidgets('signed-out users land on the login screen', (tester) async {
    await FirebaseAuth.instance.signOut();
    await tester.pumpWidget(const ProviderScope(child: BalayNimoApp()));
    await tester.pumpAndSettle(const Duration(seconds: 3));

    expect(find.text(AppStrings.login), findsWidgets);
    expect(find.byType(TextFormField), findsAtLeastNWidgets(2));
  });

  // TODO(system tests): see docs/TEST_PLAN.md ST-01 .. ST-12. Suggested order:
  //  1. register tenant -> lands on tenant home
  //  2. landlord posts listing -> admin approves -> tenant finds it in search
  //  3. tenant applies -> landlord approves -> lease signed by both
  //  4. maintenance request opened and resolved
}
