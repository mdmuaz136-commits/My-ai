import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../domain/tools/browser_tools.dart';

/// লাইভ ব্রাউজার "View / Take Over" শিট — এজেন্ট চলাকালীন ইউজার
/// একই WebView-এ হাতে লগইন/CAPTCHA/স্ক্রল করতে পারে।
class BrowserSheet extends StatefulWidget {
  const BrowserSheet({super.key, this.url});

  /// null হলে সেশনের বর্তমান পেজই দেখায়।
  final String? url;

  static Future<void> show(BuildContext context, {String? url}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.9,
        child: BrowserSheet(url: url),
      ),
    );
  }

  @override
  State<BrowserSheet> createState() => _BrowserSheetState();
}

class _BrowserSheetState extends State<BrowserSheet> {
  @override
  void initState() {
    super.initState();
    if (widget.url != null && widget.url!.isNotEmpty) {
      BrowserSession.instance.open(widget.url!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = BrowserSession.instance;
    final controller = session.debugController;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
          child: Row(
            children: [
              const Icon(Icons.open_in_browser, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Live browser — you are in control',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back, size: 20),
                onPressed: () => session.goBack(),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: const Icon(Icons.refresh, size: 20),
                onPressed: () => controller?.reload(),
              ),
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: controller == null
              ? const Center(child: Text('No page open yet'))
              : WebViewWidget(controller: controller),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Done — hand back to agent'),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
