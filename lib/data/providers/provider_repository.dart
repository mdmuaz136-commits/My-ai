import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/logger.dart';
import '../../data/db/database.dart';
import '../../data/secure/secure_storage.dart';
import '../../domain/models/models.dart';
import '../../domain/providers/llm_client.dart';
import 'anthropic_client.dart';
import 'dio_error.dart';
import 'gemini_client.dart';
import 'openai_compat_client.dart';

/// ডেটাবেজের একটি প্রোভাইডার রেকর্ড + তার মডেলের মেটাডেটা একসাথে।
class ProviderWithKey {
  const ProviderWithKey({
    required this.row,
    required this.apiKey,
    this.models = const [],
  });

  final ProviderConfig row;
  final String apiKey;
  final List<ModelInfo> models;

  String get name => row.name;
  String get apiFormat => normalizeApiFormat(row.apiFormat);
}

/// মডেলের মেটা তথ্য (DB-তে না রেখে রানটাইমে ধরা হয়; পরে টেবিলে বাড়ানো যাবে)।
class ModelInfo {
  const ModelInfo({
    required this.modelId,
    required this.displayName,
    this.supportsTools = true,
    this.priceInPer1M,
    this.priceOutPer1M,
    this.supportsVision,
  });

  final String modelId;
  final String displayName;
  final bool supportsTools;
  final double? priceInPer1M;
  final double? priceOutPer1M;

  /// Upgrade 2: মডেল ছবি বোঝে কি না — provider মেটাডেটা না দিলে
  /// [modelSupportsVision] heuristic ব্যবহার হয়।
  final bool? supportsVision;
}

/// পরিচিত vision-capable মডেল নামের heuristic (provider API সাধারণত
/// vision ক্ষমতা জানায় না — তাই সৎ অনুমান; ভুল হলেও ক্ষতি নেই, শুধু
/// ছবি পাঠানোর সময় সতর্কবার্তা দেখায়)।
bool modelSupportsVision(String modelId) {
  final id = modelId.toLowerCase();
  return RegExp(
          r'vision|gpt-4o|gpt-4\.1|gpt-4-turbo|o3|o4|gemini|claude|llava|'
          r'multimodal|-vl|pixtral|qwen.*vl|molmo|phi-3.*vision')
      .hasMatch(id);
}

/// UI সরলীকরণ: URL দেখে API format স্বয়ংক্রিয়ভাবে বের করা।
/// শুধু Gemini-র নিজস্ব এন্ডপয়েন্ট আলাদা; বাকি সব OpenAI-compatible।
String detectApiFormat(String baseUrl) {
  final u = baseUrl.toLowerCase();
  if (u.contains('generativelanguage.googleapis.com')) return 'gemini';
  if (u.contains('api.anthropic.com')) return 'anthropic';
  return 'openai';
}

/// UI সরলীকরণ: URL ডোমেইন থেকে পরিষ্কার Display Name বের করা।
String deriveProviderName(String baseUrl) {
  final known = <String, String>{
    'generativelanguage.googleapis.com': 'Gemini',
    'api.mistral.ai': 'Mistral',
    'mistral.ai': 'Mistral',
    'api.deepseek.com': 'DeepSeek',
    'deepseek.com': 'DeepSeek',
    'openrouter.ai': 'OpenRouter',
    'api.groq.com': 'Groq',
    'groq.com': 'Groq',
    'api.openai.com': 'OpenAI',
    'openai.com': 'OpenAI',
    'api.anthropic.com': 'Anthropic',
    'api.together.xyz': 'Together',
    'api.fireworks.ai': 'Fireworks',
    'api.moonshot.cn': 'Moonshot',
    'api.x.ai': 'xAI',
    'api.cohere.com': 'Cohere',
  };
  final host = Uri.tryParse(baseUrl)?.host ??
      baseUrl.replaceFirst(RegExp(r'^https?://'), '').split('/').first;
  for (final e in known.entries) {
    if (host.endsWith(e.key)) return e.value;
  }
  final cleaned =
      host.replaceFirst(RegExp(r'^(api|v1)\.'), '').split('.').first.trim();
  if (cleaned.isEmpty) return 'Custom';
  return cleaned[0].toUpperCase() + cleaned.substring(1);
}

/// Base URL স্বাভাবিকীকরণ — pure, ইউনিট-টেস্টযোগ্য:
/// trailing `/` বাদ, `//` → `/`, আর দুবার `/v1/v1` হওয়া আটকায়।
String normalizeBaseUrl(String url) {
  var u = url.trim();
  if (u.isEmpty) return u;
  u = u.replaceAll(RegExp(r'(?<!:)/{2,}'), '/');
  while (u.endsWith('/')) {
    u = u.substring(0, u.length - 1);
  }
  while (u.toLowerCase().endsWith('/v1/v1')) {
    u = u.substring(0, u.length - 3);
  }
  return u;
}

/// OpenAI-compatible কলের জন্য সঠিক /v1 ভিত্তি (দ্বিগুণ /v1 এড়ায়)।
String openAiBase(String baseUrl) {
  final b = normalizeBaseUrl(baseUrl);
  return b.toLowerCase().endsWith('/v1') ? b : '$b/v1';
}

/// `/models` এন্ডপয়েন্টই নেই এমন কাস্টম প্রক্সির জন্য — 404-এ ছোঁড়া হয়;
/// কলার চাইলে ম্যানুয়াল model ID দিয়ে সেভ করতে পারে (ব্লক করে না)।
class ModelsEndpointUnavailable implements Exception {
  ModelsEndpointUnavailable(this.detail);
  final String detail;

  @override
  String toString() => detail;
}

/// প্রোভাইডার ও কী-এর ম্যানেজার (সংক্ষিপ্ত M2 বাস্তবায়ন)।
/// সংযোগ পরীক্ষার ফলাফল — `ok` মানে URL ও key যাচাই হয়েছে।
class ConnectionTestResult {
  const ConnectionTestResult({
    required this.ok,
    this.error,
    this.modelId,
    this.notice,
    this.models = const [],
  });

  final bool ok;
  final String? error;
  final String? modelId;
  final String? notice;
  final List<ModelInfo> models;
}

class ProviderRepository {
  ProviderRepository(this._db, this._secure);

  /// UI-কে default-model পরিবর্তনের জন্য settings অ্যাক্সেস।
  AppDatabase get db => _db;

  final AppDatabase _db;
  final SecureStore _secure;

  Future<int> addProvider({
    required String name,
    required String baseUrl,
    required String apiKey,
    String apiFormat = 'openai',
  }) async {
    final id = await _db
        .into(_db.providerConfigs)
        .insert(ProviderConfigsCompanion.insert(
          name: name,
          baseUrl: baseUrl,
          apiFormat: Value(normalizeApiFormat(apiFormat)),
        ));
    await _secure.writeSecret('provider_$id', apiKey);
    return id;
  }

  Future<void> deleteProvider(int id) async {
    await (_db.delete(_db.providerConfigs)..where((p) => p.id.equals(id))).go();
    await _secure.deleteSecret('provider_$id');
  }

  Future<List<ProviderConfig>> listProviders() =>
      _db.select(_db.providerConfigs).get();

  /// Voice upgrade: প্রথম যেসব প্রোভাইডারের Base URL-এ api.groq.com আছে
  /// সেগুলোর একটার API key ফেরত দেয় — Groq Whisper voice-এর জন্য।
  /// না থাকলে null (তখন লোকাল speech_to_text fallback চলবে)।
  Future<String?> groqVoiceKey() async {
    try {
      final rows = await listProviders();
      for (final row in rows) {
        if (!row.baseUrl.toLowerCase().contains('api.groq.com')) continue;
        final key = await _secure.readSecret('provider_${row.id}');
        if (key != null && key.trim().isNotEmpty) return key.trim();
      }
    } catch (e) {
      AppLog.e('groq-voice', e);
    }
    return null;
  }

  Future<ProviderWithKey?> loadProvider(int id) async {
    final row = await (_db.select(_db.providerConfigs)
          ..where((p) => p.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return null;
    final key = await _secure.readSecret('provider_$id');
    if (key == null) return null;
    return ProviderWithKey(row: row, apiKey: key);
  }

  /// মডেল তালিকা আনে — তিন ফরম্যাটেই আসল `GET /models`:
  /// Gemini → `/v1beta/models?key=...`, Anthropic → `/v1/models`
  /// (`x-api-key` + `anthropic-version`), OpenAI-compatible → `/models`
  /// (Bearer)। 404 হলে [ModelsEndpointUnavailable] (কাস্টম প্রক্সি)।
  Future<List<ModelInfo>> fetchModels(ProviderConfig row, String apiKey) async {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      validateStatus: (c) => c != null && c < 500,
    ));
    final format = normalizeApiFormat(row.apiFormat);
    try {
      if (format == 'gemini') {
        final res = await dio.get(
          'https://generativelanguage.googleapis.com/v1beta/models',
          queryParameters: {'key': apiKey},
        );
        if (res.statusCode == 400 || res.statusCode == 401 ||
            res.statusCode == 403) {
          throw Exception('401/403: Invalid API Key — কী যাচাই করুন');
        }
        final items = res.data['models'] as List? ?? [];
        return [
          for (final m in items)
            if (m is Map<String, dynamic>)
              ModelInfo(
                modelId: (m['name'] as String).split('/').last,
                displayName: m['displayName'] as String? ?? m['name'] as String,
                supportsTools:
                    (m['supportedGenerationMethods'] as List? ?? const [])
                        .contains('generateContent'),
              ),
        ];
      }

      if (format == 'anthropic') {
        final base = normalizeBaseUrl(row.baseUrl);
        final url = base.toLowerCase().endsWith('/v1')
            ? '$base/models'
            : '$base/v1/models';
        final res = await dio.get(url, options: Options(headers: {
          'x-api-key': apiKey,
          'anthropic-version': '2023-06-01',
        }));
        if (res.statusCode == 401 || res.statusCode == 403) {
          throw Exception('401: Invalid API Key — কী যাচাই করুন');
        }
        if (res.statusCode == 404) {
          throw ModelsEndpointUnavailable('404: /models endpoint not found');
        }
        final items = res.data['data'] as List? ?? [];
        return [
          for (final m in items)
            if (m is Map<String, dynamic>)
              ModelInfo(
                modelId: m['id'] as String? ?? '',
                displayName:
                    m['display_name'] as String? ?? m['id'] as String? ?? '',
              ),
        ];
      }

      final base = openAiBase(row.baseUrl);
      final res = await dio.get('$base/models',
          options: Options(headers: {'Authorization': 'Bearer $apiKey'}));
      if (res.statusCode == 401 || res.statusCode == 403) {
        throw Exception('401: Invalid API Key — কী যাচাই করুন');
      }
      if (res.statusCode == 404) {
        throw ModelsEndpointUnavailable('404: /models endpoint not found');
      }
      final items = res.data['data'] as List? ?? [];
      return [
        for (final m in items)
          if (m is Map<String, dynamic>)
            ModelInfo(
              modelId: m['id'] as String? ?? '',
              displayName: m['id'] as String? ?? '',
            ),
      ];
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        throw ModelsEndpointUnavailable('404: /models endpoint not found');
      }
      throw Exception('Could not fetch models: '
          '${await describeDioError(e, fallback: e.message ?? 'error')}');
    }
  }

  /// /models তালিকা থেকে সেরা active chat মডেল বাছাই — **সম্পূর্ণ ডাইনামিক**,
  /// কোনো hardcoded model name নেই:
  /// ১) নন-চ্যাট মডেল বাদ (image/tts/audio/embed/guard/orpheus/robotics…)।
  /// ২) Gemini: শুধু `generateContent`-সক্ষম (supportsTools), নতুন ভার্সন
  ///    নম্বর আগে, flash/pro অগ্রাধিকার — ভবিষ্যতের `gemini-3.5-flash`-ও
  ///    অটো বেছে নেবে।
  /// ৩) বাকি: পরিচিত চ্যাট-পরিবারের (llama/qwen/deepseek/mistral/claude/gpt)
  ///    স্ট্যান্ডার্ড মডেল আগে, নতুন ভার্সন অগ্রাধিকার।
  static String? pickBestChatModel(List<ModelInfo> models,
      {String? providerHint}) {
    final nonChat = RegExp(
        r'image|imagen|veo|dall-e|flux|whisper|tts|audio|speech|realtime|'
        r'transcribe|embedding|embed|rerank|moderation|guard|shield|aqa|'
        r'orpheus|robotics|computer-use|preview-image',
        caseSensitive: false);
    final chat =
        models.where((m) => m.supportsTools && !nonChat.hasMatch(m.modelId));
    final pool = chat.isNotEmpty
        ? chat.toList()
        : models.where((m) => !nonChat.hasMatch(m.modelId)).toList();
    if (pool.isEmpty) return null;
    final hint = '${providerHint ?? ''}'.toLowerCase();
    final geminiHint = hint.contains('gemini') ||
        hint.contains('generativelanguage');

    int versionScore(String id) {
      final m = RegExp(r'(\d+)(?:\.(\d+))?').firstMatch(id);
      if (m == null) return 0;
      final major = int.tryParse(m.group(1)!) ?? 0;
      final minor = int.tryParse(m.group(2) ?? '0') ?? 0;
      return major * 100 + minor;
    }

    // টিয়ার আগে, তারপর ভার্সন — যাতে ভবিষ্যতের বড় ভার্সন-নম্বরও ভুল মডেল
    // (obscure/non-chat-family) কে এগিয়ে দিতে না পারে।
    (int, int) score(String id) {
      final s = id.toLowerCase();
      var tier = 0;
      final isGeminiModel = s.startsWith('gemini-') ||
          (geminiHint && s.contains('gemini'));
      if (isGeminiModel) {
        if (s.contains('flash')) {
          tier = 100;
          if (s.contains('lite')) tier = 98;
        } else if (s.contains('pro')) {
          tier = 90;
        } else {
          tier = 70;
        }
      } else {
        const families = [
          'llama', 'qwen', 'deepseek', 'mistral', 'gemini', 'claude', 'gpt',
        ];
        if (families.any(s.contains)) tier = 80;
        if (s.contains('instruct') || s.contains('chat')) tier += 1;
        if (s.contains('terms') || s.contains('gated')) tier -= 5;
      }
      if (s.contains('deprecated')) tier -= 100;
      if (s.contains('preview') || s.contains('exp')) tier -= 2;
      return (tier, versionScore(id));
    }

    final sorted = [...pool]..sort((a, b) {
        final (ta, va) = score(a.modelId);
        final (tb, vb) = score(b.modelId);
        if (ta != tb) return tb.compareTo(ta);
        return vb.compareTo(va);
      });
    return sorted.first.modelId;
  }

  /// UI সরলীকরণ: /models এন্ডপয়েন্ট থেকে মডেল তালিকা এনে প্রথম valid
  /// chat মডেল (tool-capable অগ্রাধিকার) global default হিসেবে সেভ করা।
  /// সফল হলে নির্বাচিত model id, ব্যর্থ হলে null (সংযোগ টেস্টে সৎভাবে জানানো হয়)।
  Future<String?> autoSelectDefaultModel(
      ProviderConfig row, String apiKey) async {
    try {
      final models = await fetchModels(row, apiKey);
      final pick = pickBestChatModel(models,
          providerHint: '${row.name} ${row.baseUrl}');
      if (pick == null) return null;
      await _db.setSetting(AppConstants.settingDefaultModel, pick);
      return pick;
    } catch (e) {
      AppLog.e('auto-model', e);
      return null;
    }
  }

  /// সংযোগ পরীক্ষা — **শুধুই `GET /models`**, কোনো ঝুঁকিপূর্ণ chat ping নেই
  /// (free-tier 429 / balance 402 / terms 400-এ আটকাবে না):
  /// ১) `/models` 200 → URL + key verified; সব চ্যাট মডেল সেভ হয়; সেরা
  ///    মডেল অটো-বাছাই হয়ে global default সেট হয়; **Connected**।
  /// ২) `/models` 404 (কাস্টম প্রক্সি) → ম্যানুয়াল model ID দিয়ে সেভ
  ///    করার সুযোগসহ Connected (notice সহ), ব্লক করা হয় না।
  Future<ConnectionTestResult> testConnection(
      ProviderConfig row, String apiKey, String modelId) async {
    try {
      final models = await fetchModels(row, apiKey);
      final chatModels = [
        for (final m in models)
          if (pickBestChatModel([m]) != null) m,
      ];
      if (models.isEmpty) {
        return ConnectionTestResult(
          ok: false,
          error: 'Provider /models returned no models — check the API key '
              'or Base URL.',
        );
      }
      await saveProviderModels(row.id, models);
      var effective = modelId;
      String? notice;
      final known = models.any((m) => m.modelId == modelId);
      if (!known) {
        final best = pickBestChatModel(models,
            providerHint: '${row.name} ${row.baseUrl}');
        if (best != null) {
          effective = best;
          await _db.setSetting(AppConstants.settingDefaultModel, best);
        } else if (modelId.isEmpty || modelId == 'default') {
          return ConnectionTestResult(
            ok: false,
            error: 'No valid chat model found — set a manual model ID in '
                'Advanced.',
          );
        }
      }
      if (chatModels.isEmpty) {
        notice =
            'No chat-capable model detected — using manual model: $effective';
      }
      return ConnectionTestResult(
        ok: true,
        modelId: effective,
        notice: notice,
        models: models,
      );
    } on ModelsEndpointUnavailable {
      // কাস্টম প্রক্সির /models নেই — ম্যানুয়াল মডেল দিয়েই সেভ করা যায়।
      if (modelId.isNotEmpty && modelId != 'default') {
        return ConnectionTestResult(
          ok: true,
          modelId: modelId,
          notice: '/models unavailable (404) — saved with manual model',
        );
      }
      return const ConnectionTestResult(
        ok: false,
        error: '404: /models endpoint not found — add a manual model ID '
            'in Advanced (optional) and try again.',
      );
    } catch (e) {
      AppLog.e('test-connection', e);
      return ConnectionTestResult(
          ok: false, error: e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// প্রোভাইডারের ফেচ করা মডেল তালিকা (settings-এ JSON হিসেবে) সেভ/লোড।
  Future<void> saveProviderModels(int providerId, List<ModelInfo> models) async {
    final json = '['
        '${[
          for (final m in models)
            '{"id":${jsonEncode(m.modelId)},"name":${jsonEncode(m.displayName)},'
            '"tools":${m.supportsTools}}'
        ].join(',')}'
        ']';
    await _db.setSetting('provider_models_$providerId', json);
  }

  Future<List<ModelInfo>> loadProviderModels(int providerId) async {
    try {
      final raw = await _db.getSetting('provider_models_$providerId');
      if (raw == null || raw.isEmpty) return const [];
      final list = (jsonDecode(raw) as List? ?? const []);
      return [
        for (final e in list)
          if (e is Map)
            ModelInfo(
              modelId: e['id']?.toString() ?? '',
              displayName: e['name']?.toString() ?? '',
              supportsTools: e['tools'] == true,
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// ফরম্যাট অনুযায়ী সঠিক LlmClient তৈরি।
  static LlmClient clientFor({
    required String apiFormat,
    required String baseUrl,
    required String apiKey,
    required String modelId,
  }) {
    switch (apiFormat) {
      case 'gemini':
        return GeminiClient(
            baseUrl: baseUrl, apiKey: apiKey, modelId: modelId);
      case 'anthropic':
        return AnthropicClient(
            baseUrl: baseUrl, apiKey: apiKey, modelId: modelId);
      default:
        return OpenAiCompatClient(
            baseUrl: baseUrl, apiKey: apiKey, modelId: modelId);
    }
  }
}

final providerRepositoryProvider = Provider<ProviderRepository>((ref) {
  return ProviderRepository(
      ref.watch(appDatabaseProvider), ref.watch(secureStoreProvider));
});

/// সব প্রোভাইডারের তালিকা (UI রিফ্রেশের জন্য)।
final providerListProvider = FutureProvider<List<ProviderConfig>>((ref) {
  final repo = ref.watch(providerRepositoryProvider);
  return repo.listProviders();
});
