import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/data/providers/gemini_client.dart';
import 'package:seek_hunter/data/providers/openai_compat_client.dart';
import 'package:seek_hunter/data/providers/provider_repository.dart';
import 'package:seek_hunter/domain/models/models.dart';

void main() {
  test('modelSupportsVision heuristic: vision মডেল চেনা যায়', () {
    expect(modelSupportsVision('gpt-4o'), isTrue);
    expect(modelSupportsVision('gemini-1.5-flash'), isTrue);
    expect(modelSupportsVision('claude-3-5-sonnet'), isTrue);
    expect(modelSupportsVision('qwen2.5-vl-7b'), isTrue);
    expect(modelSupportsVision('llama3.2'), isFalse);
    expect(modelSupportsVision('deepseek-r1'), isFalse);
  });

  test('OpenAI-compatible: ছবি সহ মেসেজ image_url data-URI পার্ট পায়', () {
    final msgs = <LlmMessage>[
      const LlmMessage(role: 'user', content: 'এই ছবিতে কী আছে?', images: [
        LlmImage(base64: 'QUJD', mimeType: 'image/jpeg'),
      ]),
    ];

    final encoded = OpenAiCompatClient.encodeMessagesPublic(msgs);

    expect(encoded, hasLength(1));
    final content = encoded.first['content'] as List<dynamic>;
    expect(content, hasLength(2));
    expect(content[0], {
      'type': 'text',
      'text': 'এই ছবিতে কী আছে?',
    });
    expect(content[1]['type'], 'image_url');
    expect(content[1]['image_url']['url'], 'data:image/jpeg;base64,QUJD');
  });

  test('OpenAI-compatible: ছবি ছাড়া মেসেজ plain string content পায়', () {
    final encoded = OpenAiCompatClient.encodeMessagesPublic(const [
      LlmMessage(role: 'user', content: 'hello'),
    ]);
    expect(encoded.first['content'], 'hello');
  });

  test('Gemini: ছবি সহ মেসেজ inlineData পার্ট পায়', () {
    final parts = GeminiClient.encodePartsPublic(const LlmMessage(
      role: 'user',
      content: 'describe',
      images: [LlmImage(base64: 'WFla', mimeType: 'image/png')],
    ));

    expect(parts, hasLength(2));
    expect(parts[0], {'text': 'describe'});
    expect(parts[1]['inlineData'], {
      'mimeType': 'image/png',
      'data': 'WFla',
    });
  });
}
