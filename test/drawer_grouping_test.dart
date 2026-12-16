import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/data/db/database.dart';
import 'package:seek_hunter/presentation/screens/drawer/app_drawer.dart';

Chat _chat(int id, {int? projectId}) => Chat(
      id: id,
      title: 'Chat $id',
      pinned: false,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 2),
      projectId: projectId,
    );

void main() {
  test('groups chats under their project headers, rest under Recent', () {
    final projects = [
      Project(
          id: 1,
          name: 'Seek Hunter app',
          createdAt: DateTime(2026, 11, 1)),
      Project(
          id: 2,
          name: 'Thesis',
          createdAt: DateTime(2026, 11, 2)),
    ];
    final chats = [
      _chat(1, projectId: 2),
      _chat(2),
      _chat(3, projectId: 1),
      _chat(4, projectId: 1),
    ];
    final groups = groupChatsByProject(projects, chats);
    expect(groups.length, 3);
    expect(groups[0].$1, 'Seek Hunter app');
    expect(groups[0].$2.length, 2);
    expect(groups[1].$1, 'Thesis');
    expect(groups[2].$1, 'Recent');
    expect(groups[2].$2.single.id, 2);
  });

  test('no projects → single Recent group', () {
    final groups = groupChatsByProject(const [], [_chat(1)]);
    expect(groups.single.$1, 'Recent');
  });
}
