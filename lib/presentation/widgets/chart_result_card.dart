import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/native/native_bridge.dart';
import '../../../domain/tools/chart_tool.dart';

/// চ্যাটের ভেতরে জেনারেট হওয়া চার্টের ইন্টারঅ্যাক্টিভ কার্ড —
/// ফুল-স্ক্রিন পিঞ্চ-জুম, গ্যালারিতে সেভ, শেয়ার, আর "View Data Table" টগল।
class ChartResultCard extends StatefulWidget {
  const ChartResultCard({
    super.key,
    required this.imagePath,
    required this.type,
    required this.title,
    this.dataTable,
  });

  final String imagePath;
  final String type;
  final String title;

  /// "View Data Table" টগলের জন্য ডেটা (labels + series)।
  final List<ChartSeries>? dataTable;

  @override
  State<ChartResultCard> createState() => _ChartResultCardState();
}

class _ChartResultCardState extends State<ChartResultCard> {
  bool _showTable = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final file = File(widget.imagePath);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () => _openViewer(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: Image.file(
                  file,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox(
                    height: 80,
                    child: Center(child: Icon(Icons.bar_chart_outlined)),
                  ),
                ),
              ),
            ),
            if (_showTable && widget.dataTable != null)
              _dataTableWidget(theme),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      '${widget.type} · ${widget.title}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Spacer(),
                  _IconAction(
                    tooltip: 'View Data Table',
                    icon: _showTable
                        ? Icons.table_chart
                        : Icons.table_chart_outlined,
                    onTap: widget.dataTable == null
                        ? null
                        : () => setState(() => _showTable = !_showTable),
                  ),
                  _IconAction(
                    tooltip: 'Save to Gallery',
                    icon: Icons.save_alt_outlined,
                    onTap: () => _saveToGallery(context),
                  ),
                  _IconAction(
                    tooltip: 'Share',
                    icon: Icons.share_outlined,
                    onTap: () => Share.shareXFiles(
                        [XFile(widget.imagePath)],
                        text: widget.title),
                  ),
                  _IconAction(
                    tooltip: 'Open full screen',
                    icon: Icons.zoom_out_map,
                    onTap: () => _openViewer(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dataTableWidget(ThemeData theme) {
    final series = widget.dataTable!;
    final rows = <TableRow>[
      TableRow(
        decoration:
            BoxDecoration(color: theme.colorScheme.surfaceContainerHighest),
        children: [
          for (final s in ['Label', ...series.map((e) => e.name)])
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(s,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    ];
    final labelCount = series.first.values.length;
    for (var i = 0; i < labelCount; i++) {
      rows.add(TableRow(
        children: [
          Padding(
            padding: const EdgeInsets.all(6),
            child: Text('#${i + 1}', style: theme.textTheme.labelSmall),
          ),
          for (final s in series)
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(s.values[i].toStringAsFixed(2),
                  style: theme.textTheme.labelSmall),
            ),
        ],
      ));
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Table(border: TableBorder.all(color: theme.dividerColor),
          children: rows),
    );
  }

  void _openViewer(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(widget.title),
        ),
        body: InteractiveViewer(
          maxScale: 6,
          child: Center(
            child: Image.file(File(widget.imagePath)),
          ),
        ),
      ),
    ));
  }

  Future<void> _saveToGallery(BuildContext context) async {
    final ok = await NativeBridge().saveImageToGallery(widget.imagePath);
    if (!context.mounted) return;
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'Saved to Pictures/SeekHunter 📁'
          : 'Could not save to gallery'),
    ));
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.tooltip,
    required this.icon,
    this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        visualDensity: VisualDensity.compact,
        icon: Icon(icon, size: 20),
        onPressed: onTap,
      ),
    );
  }
}
