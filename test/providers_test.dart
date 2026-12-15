import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/data/providers/sse_parser.dart';
import 'package:seek_hunter/data/providers/openai_compat_client.dart';
import 'package:seek_hunter/domain/models/models.dart';

void main() {
  test('SSE parser splits data lines across chunk boundaries', () {
    final p = SseParser();
    expect(p.add('data: {"a":'), isEmpty);
    expect(p.add('1}\ndata: [DON'), ['{"a":1}']);
    expect(p.add('E]\ndata: x\n'), ['[DONE]', 'x']);
    expect(p.isDone, isTrue);
  });

  test('SSE parser ignores comments and empty lines', () {
    final p = SseParser();
    expect(p.add(': keep-alive\n\ndata: y\n'), ['y']);
  });

  test('OpenAI chunk decode: text delta', () {
    final ev = OpenAiCompatClient.decodeChunkPublic(
      '{"choices":[{"delta":{"content":"Hi"}}]}',
    );
    expect(ev, isA<TextDelta>());
    expect((ev as TextDelta).delta, 'Hi');
  });

  test('OpenAI chunk decode: reasoning delta', () {
    final ev = OpenAiCompatClient.decodeChunkPublic(
      '{"choices":[{"delta":{"reasoning_content":"hmm"}}]}',
    );
    expect(ev, isA<ReasoningDelta>());
  });

  test('OpenAI chunk decode: usage event', () {
    final ev = OpenAiCompatClient.decodeChunkPublic(
      '{"usage":{"prompt_tokens":10,"completion_tokens":5}}',
    );
    expect(ev, isA<UsageEvent>());
    expect((ev as UsageEvent).usage.tokensIn, 10);
  });

  test('OpenAI chunk decode: malformed JSON becomes ErrorEvent', () {
    final ev = OpenAiCompatClient.decodeChunkPublic('{oops');
    expect(ev, isA<ErrorEvent>());
  });
}
