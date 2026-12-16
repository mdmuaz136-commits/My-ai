import 'package:drift/drift.dart' show Value;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:workmanager/workmanager.dart';

import '../../core/constants.dart';
import '../../data/db/database.dart';
import '../../data/secure/secure_storage.dart';
import '../agent/agent_loop.dart';
import '../agent/permission_gate.dart';
import '../agent/prompt_assembler.dart';
import '../agent/soul.dart';
import '../memory/memory_manager.dart';
import '../../data/providers/provider_repository.dart';
import '../providers/llm_client.dart';
import '../tools/tool.dart';
import '../tools/image_generate_tool.dart';
import '../tools/deep_research_tool.dart';
import '../tools/canvas_tool.dart';
import '../tools/youtube_tool.dart';
import '../tools/chart_tool.dart';
import '../skills/skill_loader.dart';
import '../tools/file_tools.dart';
import '../tools/file_generate.dart';
import '../tools/github_tool.dart';
import '../tools/memory_tools.dart';
import '../tools/shell_tools.dart';
import '../tools/web_tools.dart';
import 'scheduler.dart';

/// M8 (§11): WorkManager-এর headless callback — অ্যাপ বন্ধ থাকলেও নির্দিষ্ট
/// সময়ে ডিউ টাস্কগুলো এজেন্ট লুপ দিয়ে চালায়, ফলাফল নতুন চ্যাটে সেভ করে ও
/// লোকাল নোটিফিকেশন দেয়। শিডিউল রানে autonomy সর্বোচ্চ Smart — ask-ধর্মী
/// টুল ব্যাকগ্রাউন্ডে deny হয়, কারণ UI অনুমোদন নেওয়ার উপায় নেই।
const String seekScheduledTaskKey = 'seek.scheduled.run';
const String _uniqueName = 'seek-scheduled-run';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      if (task == seekScheduledTaskKey) {
        return await runDueTasksHeadless();
      }
      return true;
    } catch (_) {
      return false;
    }
  });
}

/// অ্যাপ চালু হওয়ার সময় ব্যাকগ্রাউন্ড জব নিবন্ধন। ব্যর্থ হলে চুপচাপ এগোয় —
/// শিডিউল তখন শুধু অ্যাপ খোলা অবস্থায় চলবে (সীমাবদ্ধতা README-তে লেখা আছে)।
Future<void> initBackgroundRunner() async {
  try {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      _uniqueName,
      seekScheduledTaskKey,
      frequency: const Duration(minutes: 15),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  } catch (_) {
    // WorkManager নিবন্ধন ব্যর্থ (যেমন OEM ব্যাটারি দমন) — ইন-অ্যাপ রান এখনো কাজ করবে।
  }
}

/// headless রান — টেস্ট থেকেও সরাসরি ডাকা যায়। সব ঠিকঠাক হলে true।
Future<bool> runDueTasksHeadless() async {
  final db = AppDatabase();
  final scheduler = Scheduler(db);
  try {
    final due = await scheduler.dueTasks();
    if (due.isEmpty) return true;

    final rows = await db.select(db.providerConfigs).get();
    if (rows.isEmpty) return true;
    final row = rows.first;
    final key = await SecureStore().readSecret('provider_${row.id}');
    if (key == null) return true;

    final defaultModel = await db.getSetting('default_model');
    final client = ProviderRepository.clientFor(
      apiFormat: row.apiFormat,
      baseUrl: row.baseUrl,
      apiKey: key,
      modelId:
          (defaultModel == null || defaultModel.isEmpty) ? 'default' : defaultModel,
    );

    var allOk = true;
    for (final task in due) {
      try {
        final output = await _runSingleTask(
          db: db,
          client: client,
          prompt: task.prompt,
        );
        await scheduler.markRan(task);
        await _notify(
          title: 'Seek Hunter — ${task.title}',
          body: output.isEmpty ? '(কোনো টেক্সট আসেনি)' : output,
        );
      } catch (_) {
        allOk = false;
      }
    }
    return allOk;
  } finally {
    await db.close();
  }
}

Future<String> _runSingleTask({
  required AppDatabase db,
  required LlmClient client,
  required String prompt,
}) async {
  final registry = ToolRegistry()
    ..register(WebSearchTool())
    ..register(WebFetchTool())
    ..register(TerminalRunTool())
    ..register(GitTool(patProvider: () async => null))
    ..register(GithubTool(patProvider: () async => null))
    ..register(MemoryReadTool(MemoryManager(db)))
    ..register(MemoryWriteTool(MemoryManager(db)))
    ..register(SkillLoadTool(SkillLoader()));
  registerFileTools(registry);
    registry.register(FileGenerateTool());
    registry.register(ImageGenerateTool(
      freeFallbackEnabled: () => true,
    ));
    registry.register(DeepResearchTool());
    registry.register(CanvasTool());
    registry.register(YoutubeTool());
    registry.register(ChartTool());

  final memory = MemoryManager(db);
  final savedSoul = await db.getSetting(AppConstants.settingSoulPrompt);
  final assembled = assemblePrompt(
    now: DateTime.now(),
    deviceContext: 'Seek Hunter scheduled background run (max autonomy: Smart)',
    soulPrompt:
        (savedSoul == null || savedSoul.trim().isEmpty) ? defaultSoulPrompt : savedSoul,
    tools: registry.specs(),
    memoryNotes: await memory.retrieve(prompt),
    matchedSkills: await SkillLoader().matchToTask(prompt),
  );

  final loop = AgentLoop(
    client: client,
    registry: registry,
    gate: PermissionGate(),
    // ব্যাকগ্রাউন্ডে UI নেই — ask-ধর্মী টুল deny (§11 সীমাবদ্ধতা)।
    requestApproval: (_) async => false,
    autonomyMode: AutonomyMode.smart,
    maxIterations: 25,
  );

  final buffer = StringBuffer();
  await for (final ev in loop.run(
    systemPrompt: assembled.systemMessage,
    history: const [],
    userMessage: prompt,
  )) {
    if (ev is AgentTextDelta) buffer.write(ev.delta);
  }
  final output = buffer.toString().trim();

  final chatId = await db.into(db.chats).insert(
        ChatsCompanion.insert(title: const Value('⏰ শিডিউল রান')),
      );
  await db.into(db.messages).insert(MessagesCompanion.insert(
        chatId: chatId,
        role: 'user',
        content: prompt,
      ));
  await db.into(db.messages).insert(MessagesCompanion.insert(
        chatId: chatId,
        role: 'assistant',
        content: output.isEmpty ? '(ব্যাকগ্রাউন্ড রানে টেক্সট আসেনি)' : output,
      ));
  return output;
}

Future<void> _notify({required String title, required String body}) async {
  try {
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    await plugin.show(
      DateTime.now().millisecondsSinceEpoch % 2147483647,
      title,
      body.length > 300 ? '${body.substring(0, 300)}…' : body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'seek_scheduled',
          'Scheduled tasks',
          channelDescription: 'শিডিউল করা টাস্কের ফলাফল',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      ),
    );
  } catch (_) {
    // নোটিফিকেশন ব্যর্থ হলেও ফলাফল চ্যাটে সেভ হয়ে যায়।
  }
}
