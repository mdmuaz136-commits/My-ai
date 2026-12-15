/// শিডিউল ক্যালকুলেশন — pure, টেস্টযোগ্য (§11)।
/// kind: 'once' | 'daily' | 'weekly' | 'custom'
/// spec: daily → 'HH:mm'; weekly → 'Mon,H:MM' (weekday 1=Mon..7=Sun); custom → cron-এর সরল রূপ নয়, minutes interval 'every:N'
DateTime? nextRun(String kind, String? spec, DateTime from) {
  switch (kind) {
    case 'once':
      final millis = int.tryParse(spec ?? '');
      if (millis == null) return null;
      final at = DateTime.fromMillisecondsSinceEpoch(millis);
      return at.isAfter(from) ? at : null;

    case 'daily':
      final parts = (spec ?? '09:00').split(':');
      final h = int.tryParse(parts.first);
      final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
      if (h == null) return null;
      var next = DateTime(from.year, from.month, from.day, h, m);
      if (!next.isAfter(from)) {
        next = next.add(const Duration(days: 1));
      }
      return next;

    case 'weekly':
      // spec: "1,09:00" → সোমবার ৯টা (1=Mon … 7=Sun)
      final seg = (spec ?? '1,09:00').split(',');
      final weekday = int.tryParse(seg.first);
      final timeParts = (seg.length > 1 ? seg[1] : '09:00').split(':');
      final h = int.tryParse(timeParts.first);
      if (weekday == null || h == null || weekday < 1 || weekday > 7) return null;
      final m = timeParts.length > 1 ? int.tryParse(timeParts[1]) ?? 0 : 0;
      var candidate = DateTime(from.year, from.month, from.day, h, m);
      final fromWeekday = from.weekday; // 1=Mon..7=Sun
      var diff = weekday - fromWeekday;
      if (diff < 0 || (diff == 0 && !candidate.isAfter(from))) diff += 7;
      return candidate.add(Duration(days: diff));

    case 'custom':
      final minutes = int.tryParse((spec ?? 'every:60').split(':').last);
      if (minutes == null || minutes <= 0) return null;
      return from.add(Duration(minutes: minutes));

    default:
      return null;
  }
}
