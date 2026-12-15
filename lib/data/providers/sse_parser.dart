/// SSE (Server-Sent Events) স্ট্রিম পার্সার — সম্পূর্ণ pure, টেস্টযোগ্য।
///
/// ইনপুট: নেটওয়ার্ক থেকে আসা টেক্সট টুকরো।
/// আউটপুট: প্রতিটি `data:` লাইনের payload (JSON নিজে পার্স করতে হবে)।
class SseParser {
  final _buffer = StringBuffer();
  bool _done = false;

  /// নতুন টুকরো দিন; সম্পূর্ণ data-লাইনগুলো ফেরত পাবেন।
  List<String> add(String chunk) {
    final out = <String>[];
    _buffer.write(chunk);
    final text = _buffer.toString();

    var start = 0;
    while (true) {
      final nl = text.indexOf('\n', start);
      final lineEnd = nl == -1 ? text.length : nl;
      var line = text.substring(start, lineEnd);
      if (nl == -1) {
        // অসম্পূর্ণ লাইন — পরের টুকরোর অপেক্ষা।
        _buffer
          ..clear()
          ..write(line);
        return out;
      }
      line = line.trimRight();
      if (line.endsWith('\r')) line = line.substring(0, line.length - 1);
      start = nl + 1;

      if (line.startsWith('data:')) {
        var payload = line.substring(5);
        if (payload.startsWith(' ')) payload = payload.substring(1);
        if (payload == '[DONE]') {
          _done = true;
          out.add('[DONE]');
        } else if (payload.isNotEmpty) {
          out.add(payload);
        }
      }
    }
  }

  bool get isDone => _done;
}
