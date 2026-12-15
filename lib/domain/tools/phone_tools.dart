import '../../data/native/native_bridge.dart';
import 'tool.dart';

/// ফোন অটোমেশন টুলস (§6.2) — সবগুলো `ask` (Permission Gate ধরবে)।
/// নোট: এগুলো শুধু Android অ্যাপে কাজ করে (নেটিভ ব্রিজ লাগে)।

class NotificationsReadTool extends AgentTool {
  @override
  String get name => 'notifications_read';
  @override
  String get description => 'Read current phone notifications.';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {'type': 'object'};

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) =>
      runNative((b) async {
        final list = await b.notificationsRead();
        if (list.isEmpty) return '(no notifications)';
        return [
          for (final n in list)
            if (n is Map)
              '[${n['package']}] ${n['title']}: ${n['text']} (key: ${n['key']})',
        ].join('\n');
      });
}

class NotificationReplyTool extends AgentTool {
  @override
  String get name => 'notification_reply';
  @override
  String get description =>
      'Reply to a notification (key from notifications_read).';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'key': {'type': 'string'},
          'message': {'type': 'string'},
        },
        'required': ['key', 'message'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) =>
      runNative((b) async => (await b.notificationReply(
              args['key'].toString(), args['message'].toString()))
          ? 'Reply sent.'
          : 'ERROR: could not reply (no action available on that notification).');
}

class AppOpenTool extends AgentTool {
  @override
  String get name => 'app_open';
  @override
  String get description => 'Open an app by package name (e.g. com.whatsapp).';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'package': {'type': 'string'},
        },
        'required': ['package'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) =>
      runNative((b) async => (await b.appOpen(args['package'].toString()))
          ? 'Opened ${args['package']}.'
          : 'ERROR: app not found or accessibility service off.');
}

class ScreenTool extends AgentTool {
  ScreenTool({
    required this.name,
    required this.description,
    required this.action,
  });

  @override
  final String name;
  @override
  final String description;
  final Future<String> Function(NativeBridge b, Map<String, dynamic> args) action;

  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => switch (name) {
        'screen_tap' => {
            'type': 'object',
            'properties': {
              'x': {'type': 'number'},
              'y': {'type': 'number'},
            },
            'required': ['x', 'y'],
          },
        'screen_swipe' => {
            'type': 'object',
            'properties': {
              'x1': {'type': 'number'},
              'y1': {'type': 'number'},
              'x2': {'type': 'number'},
              'y2': {'type': 'number'},
            },
            'required': ['x1', 'y1', 'x2', 'y2'],
          },
        'screen_type' => {
            'type': 'object',
            'properties': {
              'text': {'type': 'string'},
            },
            'required': ['text'],
          },
        _ => {'type': 'object'},
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) =>
      runNative((b) => action(b, args));
}

class CalendarCreateTool extends AgentTool {
  @override
  String get name => 'calendar_create';
  @override
  String get description =>
      'Create a calendar event. Times are epoch milliseconds.';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'title': {'type': 'string'},
          'startMillis': {'type': 'integer'},
          'endMillis': {'type': 'integer'},
        },
        'required': ['title', 'startMillis'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) =>
      runNative((b) async {
        final start = (args['startMillis'] as num).toInt();
        final end = args['endMillis'] != null
            ? (args['endMillis'] as num).toInt()
            : start + 3600000;
        final id = await b.calendarCreate(
            args['title'].toString(), start, end);
        return id == null ? 'ERROR: calendar write failed' : 'Event created (id $id).';
      });
}

class AlarmSetTool extends AgentTool {
  @override
  String get name => 'alarm_set';
  @override
  String get description => 'Set an alarm at epoch-millis time with a label.';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'atMillis': {'type': 'integer'},
          'label': {'type': 'string'},
        },
        'required': ['atMillis', 'label'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) =>
      runNative((b) async => (await b.alarmSet(
              (args['atMillis'] as num).toInt(), args['label'].toString()))
          ? 'Alarm set.'
          : 'ERROR: alarm not set.');
}

class SmsSendTool extends AgentTool {
  @override
  String get name => 'sms_send';
  @override
  String get description => 'Send an SMS. Always asks permission.';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'to': {'type': 'string'},
          'message': {'type': 'string'},
        },
        'required': ['to', 'message'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) =>
      runNative((b) async => (await b.smsSend(
              args['to'].toString(), args['message'].toString()))
          ? 'SMS sent.'
          : 'ERROR: SMS failed (SIM/permission).');
}

class CallStartTool extends AgentTool {
  @override
  String get name => 'call_start';
  @override
  String get description => 'Start a phone call. Always asks permission.';
  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'number': {'type': 'string'},
        },
        'required': ['number'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) =>
      runNative((b) async => (await b.callStart(args['number'].toString()))
          ? 'Calling ${args['number']}…'
          : 'ERROR: call failed (permission).');
}

/// সব ফোন টুল একবারে রেজিস্টার।
void registerPhoneTools(ToolRegistry registry) {
  registry
    ..register(NotificationsReadTool())
    ..register(NotificationReplyTool())
    ..register(AppOpenTool())
    ..register(ScreenTool(
        name: 'screen_read',
        description: 'Read visible text on the current screen.',
        action: (b, args) => b.screenRead()))
    ..register(ScreenTool(
        name: 'screen_tap',
        description: 'Tap the screen at (x, y).',
        action: (b, args) async => (await b.screenTap(
                (args['x'] as num).toDouble(), (args['y'] as num).toDouble()))
            ? 'Tapped.'
            : 'ERROR: tap failed (accessibility off?)'))
    ..register(ScreenTool(
        name: 'screen_swipe',
        description: 'Swipe from (x1,y1) to (x2,y2).',
        action: (b, args) async => (await b.screenSwipe(
              (args['x1'] as num).toDouble(),
              (args['y1'] as num).toDouble(),
              (args['x2'] as num).toDouble(),
              (args['y2'] as num).toDouble(),
            ))
            ? 'Swiped.'
            : 'ERROR: swipe failed'))
    ..register(ScreenTool(
        name: 'screen_type',
        description: 'Type text into the focused input field.',
        action: (b, args) async =>
            (await b.screenType(args['text'].toString()))
                ? 'Typed.'
                : 'ERROR: no focused field'))
    ..register(ScreenTool(
        name: 'screen_back',
        description: 'Press the Back button.',
        action: (b, args) async =>
            (await b.screenBack()) ? 'Back.' : 'ERROR'))
    ..register(ScreenTool(
        name: 'screen_home',
        description: 'Press the Home button.',
        action: (b, args) async =>
            (await b.screenHome()) ? 'Home.' : 'ERROR'))
    ..register(CalendarCreateTool())
    ..register(AlarmSetTool())
    ..register(SmsSendTool())
    ..register(CallStartTool());
}
