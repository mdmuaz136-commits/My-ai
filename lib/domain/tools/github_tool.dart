import 'package:dio/dio.dart';

import 'tool.dart';

/// github — REST API: repos/issues/PR তৈরি ও তালিকা (ask)।
/// PAT শুধু secure storage থেকে; আউটপুটে কখনো টোকেন যায় না।
class GithubTool extends AgentTool {
  GithubTool({required this.patProvider});

  final Future<String?> Function() patProvider;

  static const _api = 'https://api.github.com';

  @override
  String get name => 'github';
  @override
  String get description =>
      'GitHub via REST. actions: create_repo <name>, list_repos, '
      'create_issue <owner/repo> <title> <body>, list_issues <owner/repo>, '
      'create_pr <owner/repo> <head> <base> <title> <body>.';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'action': {'type': 'string'},
          'args': {
            'type': 'string',
            'description': 'Space-separated arguments for the action',
          },
        },
        'required': ['action', 'args'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final pat = await patProvider();
    if (pat == null || pat.isEmpty) {
      return 'ERROR: no GitHub PAT saved. Add it in Settings → Library (M6) '
          'or ask the user for a Personal Access Token.';
    }
    final dio = Dio(BaseOptions(
      headers: {
        'Authorization': 'Bearer $pat',
        'Accept': 'application/vnd.github+json',
      },
      connectTimeout: const Duration(seconds: 15),
    ));
    final action = args['action'].toString();
    final parts = (args['args']?.toString() ?? '').split(RegExp(r'\s+'))
      ..removeWhere((s) => s.isEmpty);

    try {
      switch (action) {
        case 'create_repo':
          final res = await dio.post<Map<String, dynamic>>('$_api/user/repos',
              data: {'name': parts.first, 'private': true});
          return 'Created ${res.data?['full_name']} (${res.data?['html_url']})';
        case 'list_repos':
          final res = await dio.get<List<dynamic>>('$_api/user/repos');
          return [
            for (final r in res.data ?? []) (r as Map)['full_name'],
          ].take(30).join('\n');
        case 'create_issue':
          final repo = parts.first;
          final title = parts.skip(1).take(1).join();
          final body = parts.skip(2).join(' ');
          final res = await dio.post<Map<String, dynamic>>(
              '$_api/repos/$repo/issues',
              data: {'title': title, 'body': body});
          return 'Issue #${res.data?['number']} created: ${res.data?['html_url']}';
        case 'list_issues':
          final res =
              await dio.get<List<dynamic>>('$_api/repos/${parts.first}/issues');
          return [
            for (final i in res.data ?? [])
              '#${(i as Map)['number']} ${(i)['title']}',
          ].take(30).join('\n');
        case 'create_pr':
          final repo = parts[0];
          final head = parts[1];
          final base = parts[2];
          final title = parts.skip(3).take(1).join();
          final body = parts.skip(4).join(' ');
          final res = await dio.post<Map<String, dynamic>>(
              '$_api/repos/$repo/pulls',
              data: {
                'title': title,
                'head': head,
                'base': base,
                'body': body,
              });
          return 'PR #${res.data?['number']}: ${res.data?['html_url']}';
        default:
          return 'ERROR: unknown github action "$action"';
      }
    } on DioException catch (e) {
      return 'GitHub error ${e.response?.statusCode ?? ''}: '
          '${e.response?.data ?? e.message}';
    }
  }
}
