import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

/// লাইব্রেরি: Skills, Memory, MCP — M6-এ পূর্ণ হবে।
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  static const routeName = '/library';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l.navLibrary)),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.auto_awesome_outlined),
            title: Text(l.librarySkills),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.psychology_outlined),
            title: Text(l.libraryMemory),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.hub_outlined),
            title: Text(l.libraryMcp),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {},
          ),
        ],
      ),
    );
  }
}
