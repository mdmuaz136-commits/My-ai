import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../data/db/database.dart';
import '../../../domain/scheduler/scheduler.dart';
import '../../../l10n/app_localizations.dart';

/// M8 (§11): শিডিউল টাস্ক — তৈরি, তালিকা, চালু/বন্ধ, মুছে ফেলা।
/// রান হয় WorkManager headless callback-এ (background_runner.dart)।
class TasksScreen extends ConsumerWidget {
  const TasksScreen({super.key});

  static const routeName = '/tasks';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final db = ref.watch(appDatabaseProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.navTasks)),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.accentBlue,
        child: const Icon(Icons.add_alarm_outlined),
        onPressed: () => _showCreateSheet(context, ref),
      ),
      body: StreamBuilder<List<Task>>(
        stream: (db.select(db.tasks)
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
            .watch(),
        builder: (context, snap) {
          final tasks = snap.data ?? const <Task>[];
          if (tasks.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.schedule_outlined,
                      size: 48, color: AppColors.textSecondaryDark),
                  const SizedBox(height: 12),
                  Text(
                    l.tasksEmpty,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: AppColors.textSecondaryDark,
                        ),
                  ),
                ],
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 88),
            itemCount: tasks.length,
            itemBuilder: (context, i) {
              final t = tasks[i];
              final next = t.nextRunAt;
              return ListTile(
                leading: Icon(
                  t.enabled
                      ? Icons.alarm_on_outlined
                      : Icons.alarm_off_outlined,
                  color: t.enabled
                      ? AppColors.accentBlue
                      : AppColors.textSecondaryDark,
                ),
                title: Text(t.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${_kindLabel(t.scheduleKind, t.scheduleSpec)}'
                  '${next == null || !t.enabled ? '' : '  •  ${_fmt(next)}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) async {
                    final scheduler = Scheduler(db);
                    if (v == 'toggle') {
                      await (db.update(db.tasks)
                            ..where((x) => x.id.equals(t.id)))
                          .write(TasksCompanion(enabled: Value(!t.enabled)));
                    } else if (v == 'run') {
                      await (db.update(db.tasks)..where((x) => x.id.equals(t.id)))
                          .write(TasksCompanion(
                              nextRunAt: Value(DateTime.now())));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l.tasksRunHint)),
                        );
                      }
                    } else if (v == 'delete') {
                      await (db.delete(db.tasks)..where((x) => x.id.equals(t.id)))
                          .go();
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'toggle', child: Text(l.tasksToggle)),
                    PopupMenuItem(value: 'run', child: Text(l.tasksRunNow)),
                    PopupMenuItem(value: 'delete', child: Text(l.tasksDelete)),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  String _kindLabel(String kind, String? spec) {
    switch (kind) {
      case 'once':
        final ms = int.tryParse(spec ?? '');
        return ms == null
            ? 'once'
            : 'once • ${_fmt(DateTime.fromMillisecondsSinceEpoch(ms))}';
      case 'daily':
        return 'daily • ${spec ?? ''}';
      case 'weekly':
        return 'weekly • $spec';
      case 'custom':
        return 'custom • $spec';
      default:
        return kind;
    }
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

void _showCreateSheet(BuildContext context, WidgetRef ref) {
  final titleCtrl = TextEditingController();
  final promptCtrl = TextEditingController();
  final specCtrl = TextEditingController();
  final kinds = ['once', 'daily', 'weekly', 'custom'];
  var kind = 'daily';

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.darkSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => StatefulBuilder(
      builder: (sheetCtx, setState) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppLocalizations.of(sheetCtx)!.tasksNewTitle,
              style: Theme.of(sheetCtx).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(sheetCtx)!.tasksTitleField,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: promptCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(sheetCtx)!.tasksPromptField,
                hintText: AppLocalizations.of(sheetCtx)!.tasksPromptHint,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final k in kinds)
                  ChoiceChip(
                    label: Text(k),
                    selected: kind == k,
                    onSelected: (_) => setState(() => kind = k),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: specCtrl,
              decoration: InputDecoration(
                labelText: 'spec',
                hintText: _specHint(kind),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final title = titleCtrl.text.trim();
                final prompt = promptCtrl.text.trim();
                final spec = specCtrl.text.trim();
                if (title.isEmpty || prompt.isEmpty) return;
                final scheduler = Scheduler(ref.read(appDatabaseProvider));
                try {
                  await scheduler.addTask(
                    title: title,
                    prompt: prompt,
                    kind: kind,
                    spec: spec.isEmpty ? null : spec,
                  );
                } catch (_) {
                  // invalid spec → nextRun null → addTask throws; ব্যবহারকারী আবার চেষ্টা করবে
                }
                if (sheetCtx.mounted) Navigator.pop(sheetCtx);
              },
              child: Text(AppLocalizations.of(sheetCtx)!.tasksSave),
            ),
          ],
        ),
      ),
    ),
  );
}

String _specHint(String kind) {
  switch (kind) {
    case 'once':
      return 'epoch-millis, যেমন 1735689600000';
    case 'daily':
      return '09:00';
    case 'weekly':
      return '1,09:00 (1=সোমবার)';
    case 'custom':
      return 'every:60 (মিনিট)';
    default:
      return '';
  }
}
