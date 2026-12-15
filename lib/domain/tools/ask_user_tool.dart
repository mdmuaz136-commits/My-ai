import 'tool.dart';

/// ask_user — মডেল ব্যবহারকারীকে ২–৪টা অপশন দিয়ে প্রশ্ন করতে পারে (safe)।
/// আসল UI কলব্যাক ToolContext.askUser দিয়ে আসে; এখানে সেটা না থাকলে
/// ডিফল্ট উত্তর দেয় যাতে লুপ আটকে না থাকে।
class AskUserTool extends AgentTool {
  AskUserTool({this.fallbackAnswer = 'continue'});

  final String fallbackAnswer;

  @override
  String get name => 'ask_user';
  @override
  String get description =>
      'Ask the user a clarifying question with 2-4 tappable options. '
      'Use when critical information is missing and cannot be verified.';
  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'question': {'type': 'string'},
          'options': {
            'type': 'array',
            'items': {'type': 'string'},
          },
        },
        'required': ['question', 'options'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final ask = context.askUser;
    final question = args['question'].toString();
    final options = [
      for (final o in (args['options'] as List? ?? [])) o.toString(),
    ];
    if (ask == null) {
      return 'USER_UNAVAILABLE_DEFAULT: $fallbackAnswer '
          '(no UI attached — proceed with the most sensible default and '
          'state your assumption clearly).';
    }
    final answer = await ask(question, options);
    return 'User answered: $answer';
  }
}
