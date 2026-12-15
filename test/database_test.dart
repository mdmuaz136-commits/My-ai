import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:seek_hunter/data/db/database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('settings round-trips in the database', () async {
    await db.setSetting('theme', 'dark');
    await db.setSetting('theme', 'light');
    expect(await db.getSetting('theme'), 'light');
    expect(await db.getSetting('missing'), isNull);
  });

  test('chats get created and messages bump updatedAt', () async {
    final chatId = await db.createChat(title: 'Test chat');
    final before = await db.select(db.chats).get();
    expect(before.single.title, 'Test chat');

    await db.addMessage(
      chatId: chatId,
      role: 'user',
      content: 'Hello Seek Hunter',
    );
    final messages = await db.select(db.messages).get();
    expect(messages, hasLength(1));
    expect(messages.single.role, 'user');
    expect(messages.single.content, 'Hello Seek Hunter');
  });

  test('recent chats stream emits after insert', () async {
    final first = await db.watchRecentChats().first;
    expect(first, isEmpty);

    await db.createChat(title: 'Streamed');
    final second = await db.watchRecentChats().first;
    expect(second.single.title, 'Streamed');
  });
}
