import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/data/providers/anthropic_client.dart';
import 'package:seek_hunter/data/providers/provider_repository.dart';
import 'package:seek_hunter/domain/models/models.dart';

void main() {
  group('detectApiFormat (URL থেকে auto-detect)', () {
    test('Gemini native endpoint', () {
      expect(
          detectApiFormat('https://generativelanguage.googleapis.com/v1beta'),
          'gemini');
    });

    test('Anthropic native endpoint', () {
      expect(detectApiFormat('https://api.anthropic.com/v1'), 'anthropic');
    });

    test('OpenAI-compatible by default', () {
      expect(detectApiFormat('https://api.mistral.ai/v1'), 'openai');
      expect(detectApiFormat('https://api.deepseek.com/v1'), 'openai');
      expect(detectApiFormat('https://openrouter.ai/api/v1'), 'openai');
      expect(detectApiFormat('http://localhost:11434/v1'), 'openai');
    });
  });

  group('deriveProviderName (ডোমেইন থেকে নাম)', () {
    test('known domains', () {
      expect(deriveProviderName('https://api.mistral.ai/v1'), 'Mistral');
      expect(deriveProviderName('https://api.deepseek.com/v1'), 'DeepSeek');
      expect(
          deriveProviderName('https://generativelanguage.googleapis.com/v1beta'),
          'Gemini');
      expect(deriveProviderName('https://api.anthropic.com/v1'), 'Anthropic');
      expect(deriveProviderName('https://api.groq.com/openai/v1'), 'Groq');
    });

    test('unknown domain falls back to cleaned host', () {
      expect(deriveProviderName('https://api.together.xyz/v1'), 'Together');
      expect(deriveProviderName('https://example.com/v1'), 'Example');
    });
  });

  group('AnthropicClient.encodeMessagesPublic', () {
    test('user text + image becomes content blocks', () {
      final out = AnthropicClient.encodeMessagesPublic(const [
        LlmMessage(role: 'system', content: 'be brief'),
        LlmMessage(role: 'user', content: 'look', images: [
          LlmImage(base64: 'QUJD', mimeType: 'image/jpeg'),
        ]),
      ]);
      // system বাদ — top-level ফিল্ডে যায়।
      expect(out, hasLength(1));
      expect(out.first['role'], 'user');
      final content = out.first['content'] as List;
      expect(content[0], {'type': 'text', 'text': 'look'});
      expect((content[1]['source'] as Map)['media_type'], 'image/jpeg');
      expect((content[1]['source'] as Map)['data'], 'QUJD');
    });

    test('tool result becomes user tool_result block', () {
      final out = AnthropicClient.encodeMessagesPublic(const [
        LlmMessage(
            role: 'tool', content: 'result text', toolCallId: 'call-1'),
      ]);
      expect(out.first['role'], 'user');
      final block = (out.first['content'] as List).first as Map;
      expect(block['type'], 'tool_result');
      expect(block['tool_use_id'], 'call-1');
    });

    test('assistant tool calls become tool_use blocks', () {
      final out = AnthropicClient.encodeMessagesPublic(const [
        LlmMessage(role: 'assistant', content: '', toolCalls: [
          ToolCall(
              id: 'toolu-1',
              name: 'file_read',
              arguments: {'path': 'a.txt'}),
        ]),
      ]);
      final block = (out.first['content'] as List).first as Map;
      expect(block['type'], 'tool_use');
      expect(block['name'], 'file_read');
      expect(block['input'], {'path': 'a.txt'});
    });
  });

  group('AnthropicSseDecoder', () {
    test('text deltas stream out in order', () {
      final d = AnthropicSseDecoder();
      final ev1 = d.add(jsonEncode({
        'type': 'content_block_delta',
        'delta': {'type': 'text_delta', 'text': 'নমস্কার'},
      }));
      final ev2 = d.add(jsonEncode({
        'type': 'content_block_delta',
        'delta': {'type': 'text_delta', 'text': ' world'},
      }));
      expect(
        [...ev1, ...ev2].whereType<TextDelta>().map((e) => e.delta).join(),
        'নমস্কার world',
      );
    });

    test('tool_use blocks accumulate JSON and emit ToolCallCompleted', () {
      final d = AnthropicSseDecoder();
      final events = [
        ...d.add(jsonEncode({
          'type': 'content_block_start',
          'content_block': {'type': 'tool_use', 'id': 'toolu-9', 'name': 'web_search'},
          'index': 1,
        })),
        ...d.add(jsonEncode({
          'type': 'content_block_delta',
          'delta': {
            'type': 'input_json_delta',
            'partial_json': '{"query": "seek',
          },
        })),
        ...d.add(jsonEncode({
          'type': 'content_block_delta',
          'delta': {
            'type': 'input_json_delta',
            'partial_json': ' hunter"}',
          },
        })),
        ...d.add(jsonEncode({'type': 'content_block_stop', 'index': 1})),
      ];

      final calls = events.whereType<ToolCallCompleted>().toList();
      expect(calls, hasLength(1));
      expect(calls.first.call.id, 'toolu-9');
      expect(calls.first.call.name, 'web_search');
      expect(calls.first.call.arguments, {'query': 'seek hunter'});
    });

    test('usage and stop_reason are parsed', () {
      final d = AnthropicSseDecoder();
      final ev1 = d.add(jsonEncode({
        'type': 'message_start',
        'message': {'usage': {'input_tokens': 42}},
      }));
      final ev2 = d.add(jsonEncode({
        'type': 'message_delta',
        'delta': {'stop_reason': 'tool_use'},
        'usage': {'output_tokens': 17},
      }));
      expect(ev1.whereType<UsageEvent>().first.usage.tokensIn, 42);
      expect(ev2.whereType<UsageEvent>().first.usage.tokensOut, 17);
      expect(d.stopReason, 'tool_use');
    });

    test('malformed JSON yields an honest ErrorEvent', () {
      final d = AnthropicSseDecoder();
      final events = d.add('not json at all');
      expect(events.whereType<ErrorEvent>(), hasLength(1));
    });
  });
}
