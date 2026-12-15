import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/core/error_messages.dart';
import 'package:seek_hunter/core/redaction.dart';
import 'package:seek_hunter/core/truncation.dart';

void main() {
  test('redactSecrets masks common token patterns', () {
    final out = redactSecrets(
      'curl -H "Authorization: Bearer ghp_16CharactersXXXXXXXXXXXXXX" '
      'with sk-abcdefghijklmnop12345678 key=abc123',
    );
    expect(out.contains('ghp_'), isFalse);
    expect(out.contains('sk-abcdefghijklmnop'), isFalse);
    expect(out.contains('█████'), isTrue);
  });

  test('redactSecrets masks user-provided secrets', () {
    final out = redactSecrets('token: super-secret-value-123 ok',
        secrets: ['super-secret-value-123']);
    expect(out.contains('super-secret-value-123'), isFalse);
  });

  test('smartTruncate keeps head and tail with marker', () {
    final s = 'A' * 5000 + 'MIDDLE' * 1000 + 'Z' * 5000;
    final out = smartTruncate(s, maxChars: 1000);
    expect(out.length < 1200, isTrue);
    expect(out.startsWith('AAAA'), isTrue);
    expect(out.endsWith('ZZZZ'), isTrue);
    expect(out.contains('truncated'), isTrue);
    expect(smartTruncate('short', maxChars: 1000), 'short');
  });

  test('errors are classified into friendly buckets', () {
    expect(classifyError('HTTP 401 unauthorized'), FriendlyError.auth);
    expect(classifyError('429 rate limit'), FriendlyError.rateLimit);
    expect(classifyError('connection refused'), FriendlyError.network);
    expect(classifyError('HTTP 502 bad gateway'), FriendlyError.server);
    expect(classifyError('weird thing'), FriendlyError.none);
  });
}
