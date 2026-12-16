import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/native/native_bridge.dart';

/// চ্যাটের ভেতরে জেনারেট হওয়া ছবির ইনলাইন প্রিভিউ কার্ড —
/// ফুল-স্ক্রিন পিঞ্চ-জুম ভিউয়ার, গ্যালারিতে সেভ, শেয়ার, প্রম্পট কপি, রিজেনারেট।
class ImageResultCard extends StatelessWidget {
  const ImageResultCard({
    super.key,
    required this.imagePath,
    this.prompt,
    this.backend,
    this.onRegenerate,
  });

  final String imagePath;
  final String? prompt;
  final String? backend;

  /// "Regenerate" — একই প্রম্পটে আবার চালানোর জন্য কলব্যাক।
  final void Function(String prompt)? onRegenerate;

  @override
  Widget build(BuildContext context) {
    final file = File(imagePath);
    final theme = Theme.of(context);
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
                constraints: const BoxConstraints(maxHeight: 320),
                child: Image.file(
                  file,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox(
                    height: 80,
                    child: Center(child: Icon(Icons.broken_image_outlined)),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                children: [
                  if (backend != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        backend!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ),
                  const Spacer(),
                  _IconAction(
                    tooltip: 'Save to Gallery',
                    icon: Icons.save_alt_outlined,
                    onTap: () => _saveToGallery(context),
                  ),
                  _IconAction(
                    tooltip: 'Share',
                    icon: Icons.share_outlined,
                    onTap: () => _share(),
                  ),
                  if (prompt != null) ...[
                    _IconAction(
                      tooltip: 'Copy prompt',
                      icon: Icons.copy_outlined,
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: prompt!));
                        HapticFeedback.selectionClick();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Prompt copied')),
                        );
                      },
                    ),
                    _IconAction(
                      tooltip: 'Regenerate',
                      icon: Icons.refresh_outlined,
                      onTap: () => onRegenerate?.call(prompt!),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openViewer(BuildContext context) {
    Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => _ImageViewer(imagePath: imagePath),
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
    ));
  }

  Future<void> _saveToGallery(BuildContext context) async {
    try {
      final ok = await NativeBridge().saveImageToGallery(imagePath);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok == true
            ? 'Saved to phone gallery'
            : 'Gallery save unavailable — file kept in app storage'),
      ));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save to gallery')),
      );
    }
  }

  Future<void> _share() async {
    try {
      await Share.shareXFiles([XFile(imagePath)]);
    } catch (_) {}
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({required this.tooltip, required this.icon, this.onTap});

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
    );
  }
}

/// ফুল-স্ক্রিন পিঞ্চ-টু-জুম ভিউয়ার।
class _ImageViewer extends StatefulWidget {
  const _ImageViewer({required this.imagePath});

  final String imagePath;

  @override
  State<_ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<_ImageViewer> {
  final _controller = TransformationController();
  TapDownDetails? _doubleTapDetails;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black87,
      body: Stack(
        children: [
          Center(
            child: GestureDetector(
              onDoubleTapDown: _handleDoubleTapDown,
              onDoubleTap: _handleDoubleTap,
              child: InteractiveViewer(
                transformationController: _controller,
                maxScale: 5,
                child: Image.file(File(widget.imagePath)),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _handleDoubleTapDown(TapDownDetails details) {
    _doubleTapDetails = details;
  }

  void _handleDoubleTap() {
    const scale = 2.5;
    final position = _doubleTapDetails?.localPosition ?? Offset.zero;
    _controller.value = Matrix4.identity()
      ..translate(-position.dx * (scale - 1), -position.dy * (scale - 1))
      ..scale(scale);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
