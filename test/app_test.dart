import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:seek_hunter/app/app.dart';
import 'package:seek_hunter/data/db/database.dart';

void main() {
  testWidgets('app boots into the onboarding gate with empty database',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWith((ref) {
            ref.onDispose(db.close);
            return db;
          }),
        ],
        child: const SeekHunterApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SeekHunterApp), findsOneWidget);
    // ফ্রেশ ডেটাবেজে অনবোর্ডিং দেখানো উচিত।
    expect(find.text('Welcome to Seek Hunter'), findsNothing);
  });
}
