import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/domain/ondevice/engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('on-device engine fails with an honest message (no native plugin)', () async {
    final engine = OnDeviceEnginePlaceholder();
    await expectLater(
      engine.load('models/test.gguf'),
      throwsA(isA<EngineUnavailableException>()),
    );
    await expectLater(
      engine.generate(prompt: 'hi').drain<void>(),
      throwsA(isA<EngineUnavailableException>()),
    );
  });
}
