/// M10 (§17): টুল আউটপুটের স্মার্ট ট্রাংকেশন — মাঝ বাদ দিয়ে head+tail রাখা,
/// যাতে শুরুর কনটেক্সট ও শেষের এরর/ফলাফল দুটোই মডেল দেখতে পায়। Pure ফাংশন।
String smartTruncate(String input, {int maxChars = 6000, double headRatio = 0.6}) {
  if (input.length <= maxChars) return input;
  final head = (maxChars * headRatio).floor();
  final tail = maxChars - head;
  final omitted = input.length - head - tail;
  return '${input.substring(0, head)}\n'
      '… [truncated $omitted characters] …\n'
      '${input.substring(input.length - tail)}';
}
