import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';

import 'tool.dart';

/// Aspect ratio → (width, height) ম্যাপিং (Pollinations-এর জন্য সরাসরি,
/// OpenAI-এর জন্য কাছাকাছি supported size)।
const Map<String, List<int>> kAspectSizes = {
  '1:1': [1024, 1024],
  '16:9': [1280, 720],
  '9:16': [720, 1280],
  '4:3': [1024, 768],
  '3:4': [768, 1024],
};

/// স্টাইল → প্রম্পট সাফিক্স (ভিজ্যুয়াল গাইড)।
const Map<String, String> kStyleSuffix = {
  'none': '',
  'photorealistic':
      ', ultra realistic photograph, natural lighting, 8k detail',
  'anime': ', clean anime illustration, vibrant colors, studio quality',
  'digital-art': ', polished digital art, dramatic composition, trending artstation',
  'watercolor': ', soft watercolor painting, textured paper, gentle washes',
  '3d': ', high quality 3d render, soft studio lighting, subsurface scattering',
  'minimal': ', minimalist flat design, clean shapes, generous negative space',
};

class ImageGenerationResult {
  const ImageGenerationResult({
    required this.filePath,
    required this.bytes,
    required this.backend,
    required this.finalPrompt,
  });

  final String filePath;
  final int bytes;
  final String backend;
  final String finalPrompt;
}

/// image_generate — প্রো-গ্রেড ইমেজ জেনারেশন, ৩-স্তরের স্মার্ট রাউটার:
///   1. Gemini native image model (ইউজারের Gemini key)
///   2. OpenAI-compatible /images/generations (gpt-image-1 / dall-e-3 / Flux)
///   3. Keyless Pollinations fallback (Settings-এ টগলযোগ্য)
/// সফল হলে ছবিটা অ্যাপ স্টোরেজে সেভ করে marker সহ ফলাফল দেয়।
class ImageGenerateTool extends AgentTool {
  ImageGenerateTool({
    Dio? dio,
    Future<String?> Function()? geminiKeyProvider,
    Future<String?> Function()? openaiKeyProvider,
    bool Function()? freeFallbackEnabled,
    DateTime Function()? clock,
    Random? random,
  })  : _dio = dio ?? Dio(),
        _geminiKeyProvider = geminiKeyProvider,
        _openaiKeyProvider = openaiKeyProvider,
        _freeFallbackEnabled = freeFallbackEnabled ?? _alwaysTrue,
        _clock = clock ?? _systemClock,
        _random = random ?? Random();

  static bool _alwaysTrue() => true;
  static DateTime _systemClock() => DateTime.now();

  final Dio _dio;
  final Future<String?> Function()? _geminiKeyProvider;
  final Future<String?> Function()? _openaiKeyProvider;
  final bool Function() _freeFallbackEnabled;
  final DateTime Function() _clock;
  final Random _random;

  @override
  String get name => 'image_generate';

  @override
  String get description =>
      'Generate an image from a text prompt. Supports aspect_ratio (1:1, 16:9, '
      '9:16, 4:3, 3:4), style and negative_prompt. Returns a saved image path '
      'that is shown to the user as a preview card.';

  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'prompt': {
            'type': 'string',
            'description': 'What to draw. Be specific and visual.',
          },
          'aspect_ratio': {
            'type': 'string',
            'enum': ['1:1', '16:9', '9:16', '4:3', '3:4'],
            'description': 'Image aspect ratio, default 1:1.',
          },
          'style': {
            'type': 'string',
            'enum': kStyleSuffix.keys.toList(),
            'description': 'Visual style, default none.',
          },
          'negative_prompt': {
            'type': 'string',
            'description': 'Things to avoid in the image.',
          },
        },
        'required': ['prompt'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final prompt = (args['prompt'] ?? '').toString().trim();
    if (prompt.isEmpty) return 'Error: prompt is required.';
    final aspect =
        kAspectSizes.containsKey(args['aspect_ratio']) ? args['aspect_ratio'] as String : '1:1';
    final style = kStyleSuffix.containsKey(args['style']) ? args['style'] as String : 'none';
    final negative = (args['negative_prompt'] ?? '').toString().trim();

    final size = kAspectSizes[aspect]!;
    final finalPrompt =
        '$prompt${kStyleSuffix[style]}${negative.isEmpty ? '' : '. Avoid: $negative'}';

    Object? lastError;
    ImageGenerationResult? result;

    // Backend 1: Gemini native image generation.
    try {
      final key = await _geminiKeyProvider?.call();
      if (key != null && key.isNotEmpty) {
        result = await _generateGemini(
          prompt: finalPrompt,
          aspect: aspect,
          apiKey: key,
          baseDir: context.projectRoot,
        );
      }
    } catch (e) {
      lastError = e;
    }

    // Backend 2: OpenAI-compatible /images/generations.
    if (result == null) {
      try {
        final key = await _openaiKeyProvider?.call();
        if (key != null && key.isNotEmpty) {
          result = await _generateOpenAiCompat(
            prompt: finalPrompt,
            width: size[0],
            height: size[1],
            apiKey: key,
            baseDir: context.projectRoot,
          );
        }
      } catch (e) {
        lastError = e;
      }
    }

    // Backend 3: keyless Pollinations fallback.
    if (result == null && _freeFallbackEnabled()) {
      try {
        result = await _generatePollinations(
          prompt: finalPrompt,
          width: size[0],
          height: size[1],
          negative: negative,
          baseDir: context.projectRoot,
        );
      } catch (e) {
        lastError = e;
      }
    }

    if (result == null) {
      final reason = lastError == null ? '' : ' Last error: $lastError';
      return 'Error: image generation failed on every backend.$reason';
    }

    context.log?.call('image saved via ${result.backend} '
        '(${result.bytes} bytes) → ${result.filePath}');
    // Chat UI এই marker পার্স করে ইনলাইন প্রিভিউ কার্ড দেখায়।
    return 'IMAGE SAVED: ${result.filePath} (${result.bytes} bytes) '
        '| backend: ${result.backend}';
  }

  /// পাবলিক হেল্পার — ইউনিট টেস্ট ও UI regenerate দুটোর জন্য।
  Future<ImageGenerationResult> generateForTest({
    required String prompt,
    required String aspect,
    required String style,
    required String baseDir,
    String negative = '',
  }) async {
    final size = kAspectSizes[aspect] ?? kAspectSizes['1:1']!;
    final finalPrompt =
        '$prompt${kStyleSuffix[style] ?? ''}${negative.isEmpty ? '' : '. Avoid: $negative'}';
    final result = await _generatePollinations(
      prompt: finalPrompt,
      width: size[0],
      height: size[1],
      negative: negative,
      baseDir: baseDir,
    );
    return result;
  }

  /// Gemini image-capable মডেল ডাইনামিকভাবে খোঁজা — কোনো hardcoded name
  /// নেই। `/v1beta/models` থেকে `generateContent`-সক্ষম image মডেল বেছে
  /// নেয়; ব্যর্থ হলে fallback id।
  static const String _fallbackImageModel = 'gemini-2.5-flash-image';
  String? _resolvedImageModel;

  Future<String> _resolveGeminiImageModel(String apiKey) async {
    final cached = _resolvedImageModel;
    if (cached != null) return cached;
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        'https://generativelanguage.googleapis.com/v1beta/models',
        queryParameters: {'key': apiKey, 'pageSize': 1000},
      );
      final list = res.data?['models'] as List? ?? const [];
      final ids = <String>[];
      for (final m in list) {
        if (m is! Map) continue;
        final id = m['name']?.toString().split('/').last ?? '';
        final methods = (m['supportedGenerationMethods'] as List? ?? const [])
            .map((e) => e.toString())
            .toList();
        if (RegExp(r'image', caseSensitive: false).hasMatch(id) &&
            (methods.contains('generateContent') ||
                methods.contains('predict'))) {
          ids.add(id);
        }
      }
      if (ids.isEmpty) return _fallbackImageModel;
      ids.sort((a, b) => b.compareTo(a));
      _resolvedImageModel = ids.first;
      return ids.first;
    } catch (_) {
      return _fallbackImageModel;
    }
  }

  Future<ImageGenerationResult> _generateGemini({
    required String prompt,
    required String aspect,
    required String apiKey,
    required String baseDir,
  }) async {
    final imageModel = await _resolveGeminiImageModel(apiKey);
    final res = await _dio.post<Map<String, dynamic>>(
      'https://generativelanguage.googleapis.com/v1beta/models/'
      '$imageModel:generateContent',
      queryParameters: {'key': apiKey},
      data: {
        'contents': [
          {
            'parts': [
              {'text': prompt},
            ],
          },
        ],
        'generationConfig': {
          'responseModalities': ['IMAGE'],
          'imageConfig': {'aspectRatio': aspect},
        },
      },
    );
    final candidates = res.data?['candidates'] as List?;
    final parts = candidates?.firstOrNull == null
        ? null
        : (candidates!.first as Map)['content']?['parts'] as List?;
    for (final part in parts ?? const []) {
      final inline = (part as Map)['inlineData'] as Map?;
      final b64 = inline?['data'] as String?;
      if (b64 == null || b64.isEmpty) continue;
      final bytes = base64Decode(b64);
      return _save(bytes, 'gemini', baseDir);
    }
    throw Exception('Gemini returned no image data');
  }

  Future<ImageGenerationResult> _generateOpenAiCompat({
    required String prompt,
    required int width,
    required int height,
    required String apiKey,
    required String baseDir,
  }) async {
    // gpt-image-1 সরাসরি size নেয়; অন্য ব্যাকএন্ডে কাছাকাছি মান মানিয়ে নেয়।
    final sizeStr = nearestOpenAiSize(width, height);
    final res = await _dio.post<Map<String, dynamic>>(
      'https://api.openai.com/v1/images/generations',
      options: Options(headers: {'Authorization': 'Bearer $apiKey'}),
      data: {
        'model': 'gpt-image-1',
        'prompt': prompt,
        'n': 1,
        'size': sizeStr,
      },
    );
    final data = res.data?['data'] as List?;
    for (final item in data ?? const []) {
      final b64 = (item as Map)['b64_json'] as String?;
      if (b64 == null || b64.isEmpty) continue;
      return _save(base64Decode(b64), 'openai', baseDir);
    }
    throw Exception('OpenAI-compatible endpoint returned no image');
  }

  Future<ImageGenerationResult> _generatePollinations({
    required String prompt,
    required int width,
    required int height,
    required String negative,
    required String baseDir,
  }) async {
    final seed = _random.nextInt(1 << 31);
    final q = <String, String>{
      'width': '$width',
      'height': '$height',
      'seed': '$seed',
      'nologo': 'true',
      if (negative.isNotEmpty) 'negative_prompt': negative,
    };
    final uri = Uri.https('image.pollinations.ai', '/prompt/${Uri.encodeComponent(prompt)}', q);
    final res = await _dio.get<List<int>>(
      uri.toString(),
      options: Options(
        responseType: ResponseType.bytes,
        headers: {'User-Agent': 'Mozilla/5.0 (SeekHunter)'},
        receiveTimeout: const Duration(seconds: 120),
      ),
    );
    final bytes = res.data ?? const <int>[];
    if (bytes.length < 64) throw Exception('Pollinations returned no image');
    return _save(bytes, 'pollinations', baseDir);
  }

  ImageGenerationResult _save(List<int> bytes, String backend, String baseDir) {
    final dir = Directory('$baseDir/.seekhunter/images');
    dir.createSync(recursive: true);
    final ts = _clock().millisecondsSinceEpoch;
    final file = File('${dir.path}/img_${ts}_$backend.png');
    file.writeAsBytesSync(bytes);
    return ImageGenerationResult(
      filePath: file.path,
      bytes: bytes.length,
      backend: backend,
      finalPrompt: '',
    );
  }

  /// OpenAI-র সাপোর্টেড size-গুলোর মধ্যে aspect ratio-র সবচেয়ে কাছাকাছি বেছে নেয়।
  static String nearestOpenAiSize(int width, int height) {
    const supported = [
      [1024, 1024],
      [1536, 1024],
      [1024, 1536],
    ];
    var best = supported.first;
    var bestDist = double.infinity;
    for (final s in supported) {
      final d = (log(width / s[0]).abs() + log(height / s[1]).abs());
      if (d < bestDist) {
        bestDist = d;
        best = s;
      }
    }
    return '${best[0]}x${best[1]}';
  }
}
