import 'package:flutter_test/flutter_test.dart';

import 'package:seek_hunter/domain/memory/distillation.dart';

void main() {
  test('parses memory_save tags', () {
    final r = parseDistillationTags(
        'Answer text.\n<memory_save>User prefers dark theme</memory_save>');
    expect(r.memories.single.note, 'User prefers dark theme');
    expect(r.cleanedText, 'Answer text.');
  });

  test('parses skill_save with numbered steps', () {
    final r = parseDistillationTags(
        'Done.\n<skill_save name="deploy-app">'
        '1. Run build. 2. Upload APK. 3. Verify install.</skill_save>');
    final skill = r.skills.single;
    expect(skill.slug, 'deploy-app');
    expect(skill.steps, hasLength(3));
    expect(skill.steps[0], 'Run build.');
    expect(r.cleanedText, 'Done.');
  });

  test('multiple tags and no tags', () {
    final r = parseDistillationTags('<memory_save>a</memory_save>'
        '<memory_save>b</memory_save>');
    expect(r.memories, hasLength(2));

    expect(parseDistillationTags('plain text').isEmpty, isTrue);
  });
}
