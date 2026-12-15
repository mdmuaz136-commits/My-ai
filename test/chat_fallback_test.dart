import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/domain/chat/chat_controller.dart';

void main() {
  test('retryable provider errors are detected for fallback', () {
    expect(ChatController.isRetryableError('HTTP 429 too many requests'), isTrue);
    expect(ChatController.isRetryableError('server error 503 unavailable'), isTrue);
    expect(ChatController.isRetryableError('connection refused'), isTrue);
    expect(ChatController.isRetryableError('invalid api key (401)'), isFalse);
    expect(ChatController.isRetryableError('tool xyz not found'), isFalse);
  });
}
