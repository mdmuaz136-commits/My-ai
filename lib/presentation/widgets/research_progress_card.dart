import 'package:flutter/material.dart';


/// deep_research-এর ৪-ধাপ লাইভ প্রগ্রেস কার্ড।
/// `RESEARCH STAGE n/4: label` লাইন পার্স করে কোন ধাপে আছে দেখায়।
class ResearchProgressCard extends StatelessWidget {
  const ResearchProgressCard({
    super.key,
    required this.currentStage,
    this.currentLabel,
    this.complete = false,
    this.sourceCount,
  });

  /// টুল আউটপুট/লগ থেকে `RESEARCH STAGE (\d)/4: (.+)` পার্স করে।
  static ResearchProgressCard fromOutput(String output) {
    RegExpMatch? last;
    for (final m in RegExp(r'RESEARCH STAGE (\d)/4: (.+)').allMatches(output)) {
      last = m;
    }
    final complete = output.contains('RESEARCH COMPLETE');
    var sources = 0;
    final sm = RegExp(r'RESEARCH COMPLETE — sources: (\d+)').firstMatch(output);
    if (sm != null) sources = int.tryParse(sm.group(1)!) ?? 0;
    return ResearchProgressCard(
      currentStage: complete ? 4 : int.tryParse(last?.group(1) ?? '0') ?? 0,
      currentLabel: complete ? 'Report ready' : (last?.group(2)),
      complete: complete,
      sourceCount: sources,
    );
  }

  final int currentStage;
  final String? currentLabel;
  final bool complete;
  final int? sourceCount;

  static const _stages = [
    'Planning queries',
    'Searching sources',
    'Reading pages',
    'Writing report',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                complete ? Icons.verified_outlined : Icons.travel_explore,
                size: 18,
                color: complete ? Colors.green : theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  complete ? 'Research complete' : 'Deep research…',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              if (sourceCount != null && sourceCount! > 0)
                Text(
                  '$sourceCount sources',
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: theme.colorScheme.outline),
                ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < _stages.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Icon(
                    i + 1 < currentStage || complete
                        ? Icons.check_circle
                        : (i + 1 == currentStage
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked),
                    size: 16,
                    color: i + 1 < currentStage || complete
                        ? Colors.green
                        : (i + 1 == currentStage
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outline),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _stages[i],
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: i + 1 <= currentStage || complete
                          ? null
                          : theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
          if (currentLabel != null && !complete) ...[
            const SizedBox(height: 6),
            Text(
              currentLabel!,
              style: theme.textTheme.bodySmall
                  ?.copyWith(fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }
}
