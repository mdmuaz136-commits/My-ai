/// ডোমেইন মডেল: অ্যাপের মূল ডেটা-টাইপ (DB ও UI থেকে স্বাধীন)।
library;

/// একটি মডেল-রেফারেন্স: "providerId/modelId" আকারে চিহ্নিত।
class ModelRef {
  const ModelRef({required this.providerId, required this.modelId});

  final int providerId;
  final String modelId;

  String get ref => '$providerId/$modelId';

  static ModelRef? tryParse(String? value) {
    if (value == null) return null;
    final i = value.indexOf('/');
    if (i <= 0 || i == value.length - 1) return null;
    final id = int.tryParse(value.substring(0, i));
    if (id == null) return null;
    return ModelRef(providerId: id, modelId: value.substring(i + 1));
  }

  @override
  String toString() => ref;
}

/// চ্যাট মেসেজ (মডেলে পাঠানোর রূপ)।
/// Upgrade 2: ইমেজ (vision) অ্যাটাচমেন্ট — base64 + mime type।
class LlmImage {
  const LlmImage({required this.base64, required this.mimeType});

  final String base64;
  final String mimeType;
}

class LlmMessage {
  const LlmMessage({
    required this.role,
    required this.content,
    this.toolCallId,
    this.toolName,
    this.toolCalls = const [],
    this.images = const [],
  });

  final String role; // user | assistant | system | tool
  final String content;
  final String? toolCallId; // role == 'tool' হলে কোন কলের উত্তর
  final String? toolName;
  final List<ToolCall> toolCalls; // role == 'assistant' হলে মডেলের কল-অনুরোধ
  final List<LlmImage> images; // Upgrade 2: user মেসেজের সাথে ছবি
}

/// মডেলের টুল-কল অনুরোধ।
class ToolCall {
  const ToolCall({required this.id, required this.name, required this.arguments});

  final String id;
  final String name;
  final Map<String, dynamic> arguments;
}

/// একটি টুলের সংজ্ঞা (মডেলকে যেটা দেখানো হয়)।
class ToolSpec {
  const ToolSpec({
    required this.name,
    required this.description,
    required this.parametersJsonSchema,
  });

  final String name;
  final String description;

  /// JSON Schema (OpenAI ফরম্যাট)।
  final Map<String, dynamic> parametersJsonSchema;
}

/// টোকেন ও খরচের হিসাব।
class Usage {
  const Usage({
    this.tokensIn = 0,
    this.tokensOut = 0,
    this.costUsd = 0,
  });

  final int tokensIn;
  final int tokensOut;
  final double costUsd;

  Usage copyWith({int? tokensIn, int? tokensOut, double? costUsd}) => Usage(
        tokensIn: tokensIn ?? this.tokensIn,
        tokensOut: tokensOut ?? this.tokensOut,
        costUsd: costUsd ?? this.costUsd,
      );
}

/// মডেল থেকে আসা এক টুকরো ঘটনা (streaming)।
sealed class LlmEvent {
  const LlmEvent();
}

class TextDelta extends LlmEvent {
  const TextDelta(this.delta);
  final String delta;
}

class ReasoningDelta extends LlmEvent {
  const ReasoningDelta(this.delta);
  final String delta;
}

class ToolCallDelta extends LlmEvent {
  const ToolCallDelta(this.delta);
  final String delta; // মূলত debugging-এর জন্য raw JSON টুকরো
}

class ToolCallCompleted extends LlmEvent {
  const ToolCallCompleted(this.call);
  final ToolCall call;
}

class UsageEvent extends LlmEvent {
  const UsageEvent(this.usage);
  final Usage usage;
}

class DoneEvent extends LlmEvent {
  const DoneEvent({this.stopReason = 'stop'});
  final String stopReason; // stop | tool_calls | cancelled | error
}

class ErrorEvent extends LlmEvent {
  const ErrorEvent(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
}

/// চ্যাট কলের অপশন।
class LlmOptions {
  const LlmOptions({
    this.temperature,
    this.maxTokens,
    this.cancelToken,
  });

  final double? temperature;
  final int? maxTokens;

  /// বাহির থেকে রান বাতিল করার সংকেত (Stop বাটন)।
  final CancelSignal? cancelToken;
}

/// বাতিলের সংকেত — নিজের সহজ বাস্তবায়ন (dio ছাড়া কাজ করে)।
class CancelSignal {
  bool _cancelled = false;
  final _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  void onCancel(void Function() listener) => _listeners.add(listener);
}
