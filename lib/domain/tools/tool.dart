import '../models/models.dart';

/// টুলের পারমিশন লেভেল।
enum ToolPermission { safe, ask }

/// টুল চালানোর প্রেক্ষাপট।
class ToolContext {
  ToolContext({
    required this.projectRoot,
    this.askUser,
    this.log,
  });

  /// টুলগুলো ডিফল্টভাবে এই ফোল্ডারের ভেতরেই সীমাবদ্ধ থাকবে।
  final String projectRoot;

  /// ask_user টুলের জন্য UI কলব্যাক — ২–৪টা অপশন দেখিয়ে উত্তর নেয়।
  final Future<String> Function(String question, List<String> options)?
      askUser;

  final void Function(String line)? log;
}

/// সব এজেন্ট টুলের বেস। এক টুল = এক ফাইল/ক্লাস।
abstract class AgentTool {
  String get name;
  String get description;
  ToolPermission get permission;
  Map<String, dynamic> get parametersSchema;

  Future<String> run(Map<String, dynamic> args, ToolContext context);

  ToolSpec toSpec() => ToolSpec(
        name: name,
        description: description,
        parametersJsonSchema: parametersSchema,
      );
}

/// টুল রেজিস্ট্রি — নাম ধরে খোঁজা।
class ToolRegistry {
  final Map<String, AgentTool> _tools = {};

  void register(AgentTool tool) => _tools[tool.name] = tool;

  AgentTool? lookup(String name) => _tools[name];

  List<ToolSpec> specs() => [for (final t in _tools.values) t.toSpec()];

  List<String> get names => _tools.keys.toList();
}
