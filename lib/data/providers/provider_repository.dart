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

/// প্রোভাইডার ও কী-এর ম্যানেজার (সংক্ষিপ্ত M2 বাস্তবায়ন)।
class ProviderRepository {
  ProviderRepository(this._db, this._secure);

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

  /// মডেল তালিকা আনে (/models বা Gemini models)।
  Future<List<ModelInfo>> fetchModels(ProviderConfig row, String apiKey) async {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ));
    final format = normalizeApiFormat(row.apiFormat);
    try {
      if (format == 'gemini') {
        final res = await dio.get(
          'https://generativelanguage.googleapis.com/v1beta/models',
          queryParameters: {'key': apiKey},
        );
        final items = res.data['models'] as List? ?? [];
        return [
          for (final m in items)
            if (m is Map<String, dynamic>)
              ModelInfo(
                modelId: (m['name'] as String).split('/').last,
                displayName: m['displayName'] as String? ?? m['name'] as String,
                supportsTools: (m['supportedGenerationMethods'] as List? ?? [])
                    .contains('generateContent'),
              ),
        ];
      }

      var base = row.baseUrl.trim();
      if (base.endsWith('/')) base = base.substring(0, base.length - 1);
      if (!base.endsWith('/v1')) base = '$base/v1';
      final res = await dio.get('$base/models',
          options: Options(headers: {'Authorization': 'Bearer $apiKey'}));
      final items = res.data['data'] as List? ?? [];
      return [
        for (final m in items)
          if (m is Map<String, dynamic>)
            ModelInfo(
              modelId: m['id'] as String,
              displayName: m['id'] as String,
            ),
      ];
    } on DioException catch (e) {
      throw Exception('Could not fetch models: '
          '${await describeDioError(e, fallback: e.message ?? 'error')}');
    }
  }

  /// /models তালিকা থেকে সেরা active chat মডেল বাছাই:
  /// ১) সব প্রোভাইডারে নন-চ্যাট মডেল (image/tts/embed/rerank/guard…) বাদ।
  /// ২) প্রোভাইডার-ভিত্তিক পরিচিত ভালো মডেলের priority তালিকা।
  /// ৩) না মিললে tool-capable প্রথম মডেল, নতুন সংস্করণ অগ্রাধিকার।
  static String? pickBestChatModel(List<ModelInfo> models,
      {String? providerHint}) {
    final nonChat = RegExp(
        r'image|imagen|veo|dall-e|flux|whisper|tts|audio|speech|realtime|'
        r'transcribe|embedding|embed|rerank|moderation|guard|shield|aqa');
    final chat =
        models.where((m) => m.supportsTools && !nonChat.hasMatch(m.modelId));
    final pool = chat.isNotEmpty
        ? chat.toList()
        : models.where((m) => !nonChat.hasMatch(m.modelId)).toList();
    if (pool.isEmpty) return null;
    final ids = pool.map((m) => m.modelId).toList();
    final hint = (providerHint ?? '').toLowerCase();

    // প্রোভাইডার-ভিত্তিক স্মার্ট priority।
    final priorities = <RegExp, List<RegExp>>{
      RegExp('gemini', caseSensitive: false): [
        RegExp(r'^gemini-2\.5-flash$', caseSensitive: false),
        RegExp(r'^gemini-2\.5-flash-lite', caseSensitive: false),
        RegExp(r'^gemini-2\.0-flash', caseSensitive: false),
        RegExp(r'^gemini-', caseSensitive: false),
      ],
      RegExp('groq', caseSensitive: false): [
        RegExp('llama-3\\.3-70b-versatile', caseSensitive: false),
        RegExp('llama-3\\.1-8b-instant', caseSensitive: false),
      ],
      RegExp('mistral', caseSensitive: false): [
        RegExp('mistral-small-latest', caseSensitive: false),
        RegExp('mistral-large-latest', caseSensitive: false),
        RegExp('codestral-latest', caseSensitive: false),
      ],
      RegExp('deepseek', caseSensitive: false): [
        RegExp('deepseek-chat', caseSensitive: false),
        RegExp('deepseek-reasoner', caseSensitive: false),
      ],
      RegExp('anthropic|claude', caseSensitive: false): [
        RegExp('claude-sonnet-4', caseSensitive: false),
        RegExp('claude-3-7-sonnet', caseSensitive: false),
        RegExp('claude-3-5-sonnet', caseSensitive: false),
        RegExp('claude-3-5-haiku', caseSensitive: false),
      ],
    };

    for (final entry in priorities.entries) {
      final applies = hint.contains(entry.key) ||
          ids.any((id) => id.toLowerCase().contains(
              entry.key.pattern.toLowerCase().replaceAll('\\', '')));
      if (!applies) continue;
      for (final p in entry.value) {
        for (final id in ids) {
          if (p.hasMatch(id)) return id;
        }
      }
    }

    // OpenRouter/custom: প্রথম valid টেক্সট-চ্যাট মডেল (টুল-ক্যাপাবল আগে)।
    int score(String id) {
      final s = id.toLowerCase();
      var v = 0;
      if (s.contains('2.5')) {
        v += 4;
      } else if (s.contains('2.0')) {
        v += 2;
      }
      if (s.contains('flash')) v += 3;
      if (s.contains('latest')) v += 1;
      if (s.contains('deprecated')) v -= 5;
      if (s.contains('preview') || s.contains('exp')) v -= 1;
      return v;
    }

    final sorted = [...pool]..sort(
        (a, b) => score(b.modelId).compareTo(score(a.modelId)),
      );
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

  /// সংযোগ পরীক্ষা — সফল হলে null, ব্যর্থ হলে ত্রুটি-বার্তা।
  ///
  /// Gemini ও OpenAI-compatible ফরম্যাটে প্রথমে আসল `GET /models` চালায়
  /// (hardcoded/deprecated model name-এ আটকে যাওয়া এড়াতে)। /models সফল
  /// হলে সেরা active chat মডেল স্বয়ংক্রিয়ভাবে বেছে global default হিসেবে
  /// সেভ করে — তারপর ছোট chat ping দিয়ে streaming যাচাই করে।
  Future<String?> testConnection(
      ProviderConfig row, String apiKey, String modelId) async {
    final format = normalizeApiFormat(row.apiFormat);
    var effectiveModel = modelId;

    if (format == 'gemini' || format == 'openai') {
      try {
        final models = await fetchModels(row, apiKey);
        if (models.isEmpty) {
          return 'Provider /models returned no models — check the API key '
              'or Base URL.';
        }
        final known = models.any((m) => m.modelId == modelId);
        if (!known) {
          final best = pickBestChatModel(models,
              providerHint: '${row.name} ${row.baseUrl}');
          if (best != null) {
            effectiveModel = best;
            await _db.setSetting(AppConstants.settingDefaultModel, best);
          }
        }
      } catch (e) {
        AppLog.e('test-connection', e);
        return e.toString().replaceFirst('Exception: ', '');
      }
    }

    try {
      final client = clientFor(
        apiFormat: format,
        baseUrl: row.baseUrl,
        apiKey: apiKey,
        modelId: effectiveModel,
      );
      final events = await client
          .streamChat(messages: const [
        LlmMessage(role: 'user', content: 'ping'),
      ])
          .toList();
      for (final e in events) {
        if (e is ErrorEvent) return e.message;
      }
      return null;
    } catch (e) {
      AppLog.e('test-connection', e);
      return e.toString();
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
