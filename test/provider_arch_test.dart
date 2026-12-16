import 'package:flutter_test/flutter_test.dart';
import 'package:seek_hunter/data/providers/provider_repository.dart';

ModelInfo _m(String id, {bool tools = true}) =>
    ModelInfo(modelId: id, displayName: id, supportsTools: tools);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('normalizeBaseUrl', () {
    test('strips trailing slash', () {
      expect(normalizeBaseUrl('https://api.mistral.ai/v1/'),
          'https://api.mistral.ai/v1');
    });

    test('collapses double slashes (not after scheme)', () {
      expect(normalizeBaseUrl('https://api.x.com//v1//models'),
          'https://api.x.com/v1/models');
    });

    test('collapses duplicated /v1/v1', () {
      expect(normalizeBaseUrl('https://openrouter.ai/api/v1/v1'),
          'https://openrouter.ai/api/v1');
    });

    test('keeps clean url untouched', () {
      expect(normalizeBaseUrl('https://api.groq.com/openai/v1'),
          'https://api.groq.com/openai/v1');
    });
  });

  group('openAiBase', () {
    test('appends /v1 when missing', () {
      expect(openAiBase('https://api.deepseek.com'),
          'https://api.deepseek.com/v1');
    });

    test('keeps existing /v1', () {
      expect(openAiBase('https://openrouter.ai/api/v1'),
          'https://openrouter.ai/api/v1');
    });
  });

  group('dynamic pickBestChatModel (no hardcoded names)', () {
    test('future gemini-3.5-flash beats older hardcoded favorites', () {
      final picked = ProviderRepository.pickBestChatModel([
        _m('gemini-2.5-flash'),
        _m('gemini-3.5-flash'),
        _m('gemini-1.5-pro'),
      ]);
      expect(picked, 'gemini-3.5-flash');
    });

    test('flash preferred over pro at same version', () {
      final picked = ProviderRepository.pickBestChatModel([
        _m('gemini-2.5-pro'),
        _m('gemini-2.5-flash'),
      ]);
      expect(picked, 'gemini-2.5-flash');
    });

    test('non-gemini model with tools=false still eligible when pool empty',
        () {
      final picked = ProviderRepository.pickBestChatModel([
        _m('gemini-2.5-flash', tools: false),
        _m('gemini-2.5-flash-lite', tools: false),
      ]);
      expect(picked, 'gemini-2.5-flash');
    });

    test('universal exclusion: orpheus/robotics/computer-use excluded', () {
      final picked = ProviderRepository.pickBestChatModel([
        _m('orpheus-3b'),
        _m('computer-use-preview'),
        _m('robotics-erm'),
        _m('qwen-2.5-72b-instruct'),
      ]);
      expect(picked, 'qwen-2.5-72b-instruct');
    });

    test('known chat families scored above obscure models', () {
      final picked = ProviderRepository.pickBestChatModel([
        _m('some-obscure-model-v9'),
        _m('llama-3.3-70b-versatile'),
      ], providerHint: 'Groq');
      expect(picked, 'llama-3.3-70b-versatile');
    });

    test('deprecated model loses to active older model', () {
      final picked = ProviderRepository.pickBestChatModel([
        _m('gemini-2.0-flash-deprecated'),
        _m('gemini-1.5-flash'),
      ]);
      expect(picked, 'gemini-1.5-flash');
    });

    test('returns null when no valid model', () {
      expect(ProviderRepository.pickBestChatModel([]), isNull);
    });
  });
}
