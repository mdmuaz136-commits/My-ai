import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../sandbox/linux_sandbox.dart';
import 'tool.dart';

/// সমর্থিত চার্ট টাইপ।
const List<String> kChartTypes = [
  'bar',
  'grouped_bar',
  'line',
  'area',
  'pie',
  'donut',
  'scatter',
];

/// চার্ট ইনপুট ভ্যালিডেশন — pure, ইউনিট-টেস্টযোগ্য।
/// সমস্যা থাকলে মানুষ-পাঠযোগ্য এরর স্ট্রিং, না থাকলে null।
String? validateChartData({
  required String type,
  required List<String> labels,
  required List<ChartSeries> series,
}) {
  if (!kChartTypes.contains(type)) {
    return 'Unknown chart type "$type". Supported: ${kChartTypes.join(', ')}.';
  }
  if (labels.isEmpty) return 'labels must not be empty.';
  if (series.isEmpty) return 'series must not be empty.';
  if (type == 'pie' || type == 'donut') {
    if (series.length > 1) {
      return 'pie/donut charts accept exactly one series.';
    }
    if (labels.length < 2) {
      return 'pie/donut charts need at least 2 labels.';
    }
  }
  if (type == 'grouped_bar' && series.length < 2) {
    return 'grouped_bar needs at least 2 series.';
  }
  if (type == 'scatter') {
    for (final s in series) {
      if (s.values.length != labels.length) {
        return 'scatter series "${s.name}" must have x values per label '
            '(${s.values.length} given, ${labels.length} expected).';
      }
    }
  }
  for (final s in series) {
    if (s.values.isEmpty) return 'series "${s.name}" has no values.';
    if (type != 'scatter' && s.values.length != labels.length) {
      return 'series "${s.name}" has ${s.values.length} values but there are '
          '${labels.length} labels — counts must match.';
    }
    for (final v in s.values) {
      if (v.isNaN || v.isInfinite) {
        return 'series "${s.name}" contains a NaN/Infinity value.';
      }
    }
  }
  return null;
}

/// ম্যাটপ্লটলিব পাইথন স্ক্রিপ্ট বিল্ডার — pure, ইউনিট-টেস্টযোগ্য।
String buildMatplotlibScript({
  required String type,
  required String title,
  required List<String> labels,
  required List<ChartSeries> series,
  required bool dark,
  required bool dataLabels,
  required String outPath,
}) {
  final pyType = switch (type) {
    'line' => 'line',
    'area' => 'area',
    'pie' => 'pie',
    'donut' => 'donut',
    'scatter' => 'scatter',
    _ => 'bar',
  };
  final bg = dark ? '#191918' : '#FFFFFF';
  final fg = dark ? '#F5F4EF' : '#141413';
  final grid = dark ? '#333330' : '#E5E4DF';
  final sb = StringBuffer()
    ..writeln('import matplotlib')
    ..writeln("matplotlib.use('Agg')")
    ..writeln('import matplotlib.pyplot as plt')
    ..writeln("import numpy as np")
    ..writeln('BG, FG, GRID = "$bg", "$fg", "$grid"')
    ..writeln("plt.rcParams.update({'figure.facecolor': BG, 'axes.facecolor': BG,"
        " 'text.color': FG, 'axes.edgecolor': FG, 'axes.labelcolor': FG,"
        " 'xtick.color': FG, 'ytick.color': FG, 'font.size': 11})")
    ..writeln('labels = ${_pyStrList(labels)}')
    ..writeln('series = ${_pySeriesList(series)}');
  if (pyType == 'pie' || pyType == 'donut') {
    sb
      ..writeln('vals = series[0][1]')
      ..writeln("fig, ax = plt.subplots(figsize=(8, 8), dpi=220)")
      ..writeln('explode = [0.03] * len(vals)')
      ..writeln('wedges, texts, autotexts = ax.pie('
          'vals, labels=labels, autopct="%1.1f%%", explode=explode, '
          'pctdistance=0.8, startangle=90, '
          'wedgeprops={"edgecolor": BG, "linewidth": 1.5}, '
          'textprops={"color": FG})')
      ..writeln('for t in autotexts: t.set_color(BG)')
      ..writeln("ax.set_title(${_pyStr(title)}, color=FG, fontsize=14, pad=16)");
    if (pyType == 'donut') {
      sb.writeln("ax.add_artist(plt.Circle((0, 0), 0.55, color=BG))");
    }
  } else if (pyType == 'scatter') {
    sb
      ..writeln("fig, ax = plt.subplots(figsize=(10, 6), dpi=220)")
      ..writeln('rng = np.random.default_rng(42)')
      ..writeln('for i, (name, vals) in enumerate(series):')
      ..writeln('    xs = np.arange(len(vals)) if len(set(vals)) == len(vals) '
          'else vals')
      ..writeln('    ys = vals if len(set(vals)) == len(vals) else '
          'rng.uniform(0, 1, len(vals))')
      ..writeln("    ax.scatter(xs, ys, s=60, alpha=0.85, label=name)")
      ..writeln("ax.set_title(${_pyStr(title)}, color=FG, fontsize=14, pad=16)")
      ..writeln('ax.grid(True, color=GRID, linewidth=0.6, alpha=0.7)')
      ..writeln('ax.legend(frameon=False, loc="best", bbox_to_anchor=(1.02, 1))')
      ..writeln('fig.tight_layout()');
  } else {
    final kind = pyType == 'area'
        ? 'stackplot'
        : (pyType == 'line' ? 'plot' : 'bar');
    sb
      ..writeln("fig, ax = plt.subplots(figsize=(10, 6), dpi=220)");
    if (kind == 'stackplot') {
      sb.writeln('ax.stackplot(range(len(labels)), *[s[1] for s in series], '
          'labels=[s[0] for s in series], alpha=0.9)');
    } else if (kind == 'plot') {
      sb.writeln('for name, vals in series: ax.plot(labels, vals, '
          'marker="o", linewidth=2.2, label=name)');
    } else {
      sb
        ..writeln('x = np.arange(len(labels))')
        ..writeln('width = 0.8 / len(series)')
        ..writeln('for i, (name, vals) in enumerate(series):')
        ..writeln('    ax.bar(x + i * width, vals, width, label=name)')
        ..writeln('ax.set_xticks(x + width * (len(series) - 1) / 2)')
        ..writeln('ax.set_xticklabels(labels, rotation=20, ha="right")');
    }
    if (dataLabels && kind != 'stackplot') {
      sb
        ..writeln('for name, vals in series:')
        ..writeln('    offset = 0.8 / len(series) * (series.index((name, vals)) + 0.5) '
          'if "$kind" == "bar" else 0')
        ..writeln('    for xi, v in enumerate(vals):')
        ..writeln('        ax.annotate(str(v), (xi + offset if "$kind" == "bar" '
          'else xi, v), textcoords="offset points", xytext=(0, 4), '
          'ha="center", fontsize=8, color=FG)');
    }
    sb
      ..writeln("ax.set_title(${_pyStr(title)}, color=FG, fontsize=14, pad=16)")
      ..writeln('ax.grid(True, axis="y", color=GRID, linewidth=0.6, alpha=0.7)')
      ..writeln('ax.legend(frameon=False, loc="best", bbox_to_anchor=(1.02, 1))')
      ..writeln('fig.tight_layout()');
  }
  sb
    ..writeln("fig.savefig(${_pyStr(outPath)}, dpi=220, facecolor=BG, "
        "bbox_inches='tight')")
    ..writeln('print("PY_CHART_OK")');
  return sb.toString();
}

String _pyStr(String s) => '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

String _pyStrList(List<String> items) =>
    '[${items.map(_pyStr).join(', ')}]';

String _pySeriesList(List<ChartSeries> series) => '[${[
      for (final s in series)
        '(${_pyStr(s.name)}, [${s.values.map((v) => v.toStringAsFixed(6)).join(', ')}])'
    ].join(', ')}]';

/// একটি ডেটা সিরিজ (নাম + মান)।
class ChartSeries {
  const ChartSeries({required this.name, required this.values});
  final String name;
  final List<double> values;

  static ChartSeries fromJson(Map<String, dynamic> j) => ChartSeries(
        name: '${j['name'] ?? 'Series'}',
        values: [
          for (final v in (j['values'] as List? ?? const []))
            (v is num) ? v.toDouble() : (double.tryParse('$v') ?? 0.0),
        ],
      );
}

/// Flutter নেটিভ রেন্ডারার (Engine 2) — CustomPainter → PictureRecorder → PNG।
/// proot না থাকলে বা matplotlib না থাকলেও সাথে সাথে চার্ট তৈরি হয়।
class FlutterChartRenderer {
  static const _palette = [
    Color(0xFF5B5BD6),
    Color(0xFFD97757),
    Color(0xFF22C55E),
    Color(0xFFEAB308),
    Color(0xFFEC4899),
    Color(0xFF06B6D4),
    Color(0xFF8B5CF6),
  ];

  static ThemeData _themeData(bool dark) => ThemeData(
        useMaterial3: true,
        brightness: dark ? Brightness.dark : Brightness.light,
      );

  /// চার্ট PNG রেন্ডার করে ফাইলে লেখে; রিটার্ন করে ফাইল পাথ।
  static Future<String> renderToFile({
    required String type,
    required String title,
    required List<String> labels,
    required List<ChartSeries> series,
    required bool dark,
    required bool dataLabels,
    required String outPath,
  }) async {
    final scale = 3.0; // ~220 DPI-র কাছাকাছি (logical 1100x660 px × 3)
    const logicalWidth = 1100.0;
    final logicalHeight = (type == 'pie' || type == 'donut') ? 900.0 : 640.0;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder,
        Rect.fromLTWH(0, 0, logicalWidth, logicalHeight));
    final theme = _themeData(dark);
    _paint(
      canvas,
      type: type,
      title: title,
      labels: labels,
      series: series,
      dark: dark,
      dataLabels: dataLabels,
      theme: theme,
      size: Size(logicalWidth, logicalHeight),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(
        (logicalWidth * scale).round(), (logicalHeight * scale).round());
    final byteData =
        await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();
    final file = File(outPath);
    await file.writeAsBytes(bytes, flush: true);
    return outPath;
  }

  /// ক্যানভাসে পুরো চার্ট আঁকে (উইজেট প্রিভিউ ও PNG দুজনেই ব্যবহার করে)।
  static void _paint(
    Canvas canvas, {
    required String type,
    required String title,
    required List<String> labels,
    required List<ChartSeries> series,
    required bool dark,
    required bool dataLabels,
    required ThemeData theme,
    required Size size,
  }) {
    final bg = dark ? const Color(0xFF191918) : const Color(0xFFFFFFFF);
    final fg = dark ? const Color(0xFFF5F4EF) : const Color(0xFF141413);
    final grid = dark ? const Color(0xFF333330) : const Color(0xFFE5E4DF);
    final muted = dark ? const Color(0xFF9B9A95) : const Color(0xFF6B6A65);

    canvas.drawRect(Offset.zero & size, Paint()..color = bg);

    final titleStyle = TextStyle(
        color: fg, fontSize: 22, fontWeight: FontWeight.w700);
    final labelStyle = TextStyle(color: muted, fontSize: 13);
    final tp = TextPainter(textDirection: TextDirection.ltr);

    void drawText(String text, TextStyle style, Offset center) {
      tp
        ..text = TextSpan(text: text, style: style)
        ..layout();
      tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
    }

    drawText(title, titleStyle, Offset(size.width / 2, 34));

    const plotLeft = 70.0;
    const plotTop = 80.0;
    final plotRight = size.width - 150;
    final plotBottom = size.height - 90.0;
    final plot = Rect.fromLTRB(plotLeft, plotTop, plotRight, plotBottom);

    if (type == 'pie' || type == 'donut') {
      _paintPie(canvas,
          type: type,
          labels: labels,
          series: series.single,
          center: Offset(size.width / 2, (plotTop + plotBottom) / 2 + 20),
          radius: math.min(plot.width, plot.height) / 2 - 10,
          dark: dark,
          dataLabels: dataLabels);
      // লেজেন্ড
      var ly = plotTop + 30.0;
      for (var i = 0; i < labels.length && i < 12; i++) {
        canvas.drawRect(
            Rect.fromLTWH(plotRight + 30, ly, 14, 14),
            Paint()
              ..color = _palette[i % _palette.length]
              ..style = PaintingStyle.fill);
        drawText(labels[i], labelStyle,
            Offset(plotRight + 90, ly + 7));
        ly += 26;
      }
      return;
    }

    final allValues = [for (final s in series) ...s.values];
    var maxV = allValues.reduce(math.max);
    var minV = math.min(0.0, allValues.reduce(math.min));
    if (maxV == minV) maxV = minV + 1;
    final range = maxV - minV;

    // গ্রিড + y লেবেল
    final yTicks = 5;
    for (var i = 0; i <= yTicks; i++) {
      final v = minV + range * i / yTicks;
      final y = plotBottom - (v - minV) / range * plot.height;
      canvas.drawLine(Offset(plotLeft, y), Offset(plotRight, y),
          Paint()..color = grid..strokeWidth = 1);
      drawText(_fmtNum(v), labelStyle, Offset(plotLeft - 34, y));
    }

    // x লেবেল
    for (var i = 0; i < labels.length; i++) {
      final x = _xFor(i, labels.length, plot);
      drawText(labels[i], labelStyle, Offset(x, plotBottom + 18));
    }

    final n = labels.length;
    if (type == 'bar' || type == 'grouped_bar') {
      final groupWidth = plot.width / n;
      final barWidth = groupWidth * 0.8 / series.length;
      for (var si = 0; si < series.length; si++) {
        final s = series[si];
        final color = _palette[si % _palette.length];
        for (var i = 0; i < n; i++) {
          final v = s.values[i];
          final y0 = plotBottom - (v.clamp(minV, maxV) - minV) / range * plot.height;
          final x0 = _xFor(i, n, plot) -
              groupWidth * 0.4 +
              si * barWidth;
          canvas.drawRect(
              Rect.fromLTRB(x0, y0, x0 + barWidth * 0.92, plotBottom),
              Paint()..color = color);
          if (dataLabels) {
            drawText(_fmtNum(v), labelStyle, Offset(x0 + barWidth * 0.46,
                math.max(plotTop + 8, y0 - 10)));
          }
        }
      }
    } else if (type == 'line' || type == 'area' || type == 'scatter') {
      for (var si = 0; si < series.length; si++) {
        final s = series[si];
        final color = _palette[si % _palette.length];
        final pts = [
          for (var i = 0; i < n; i++)
            Offset(_xFor(i, n, plot),
                plotBottom - (s.values[i].clamp(minV, maxV) - minV) / range * plot.height),
        ];
        if (type == 'area') {
          final path = Path()
            ..moveTo(pts.first.dx, plotBottom);
          for (final p in pts) {
            path.lineTo(p.dx, p.dy);
          }
          path.lineTo(pts.last.dx, plotBottom);
          path.close();
          canvas.drawPath(
              path,
              Paint()
                ..color = color.withValues(alpha: 0.35)
                ..style = PaintingStyle.fill);
        }
        if (type != 'scatter') {
          final paint = Paint()
            ..color = color
            ..strokeWidth = 3
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round;
          canvas.drawPoints(ui.PointMode.polygon, pts, paint);
        }
        for (final p in pts) {
          canvas.drawCircle(p, type == 'scatter' ? 6 : 4, Paint()..color = color);
          if (dataLabels && type != 'scatter') {
            drawText(_fmtNum(s.values[pts.indexOf(p)]), labelStyle,
                Offset(p.dx, p.dy - 12));
          }
        }
      }
    }

    // লেজেন্ড (মাল্টি-সিরিজ)
    if (series.length > 1) {
      var ly = plotTop + 8.0;
      for (var si = 0; si < series.length; si++) {
        canvas.drawRect(Rect.fromLTWH(plotRight + 20, ly, 14, 14),
            Paint()..color = _palette[si % _palette.length]);
        drawText(series[si].name, labelStyle, Offset(plotRight + 78, ly + 7));
        ly += 26;
      }
    }
  }

  static void _paintPie(
    Canvas canvas, {
    required String type,
    required List<String> labels,
    required ChartSeries series,
    required Offset center,
    required double radius,
    required bool dark,
    required bool dataLabels,
  }) {
    final fg = dark ? const Color(0xFFF5F4EF) : const Color(0xFF141413);
    final total = series.values.fold(0.0, (a, b) => a + b);
    var start = -math.pi / 2;
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (var i = 0; i < series.values.length; i++) {
      final frac = total == 0 ? 0.0 : series.values[i] / total;
      final sweep = frac * 2 * math.pi;
      final paint = Paint()
        ..color = _palette[i % _palette.length]
        ..style = PaintingStyle.fill;
      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawArc(rect, start, sweep, true, paint);
      if (dataLabels && frac >= 0.04) {
        final mid = start + sweep / 2;
        final r = type == 'donut' ? radius * 0.78 : radius * 0.62;
        final pos = center + Offset(math.cos(mid) * r, math.sin(mid) * r);
        tp
          ..text = TextSpan(
              text: '${(frac * 100).toStringAsFixed(1)}%',
              style: TextStyle(
                  color: fg, fontSize: 12, fontWeight: FontWeight.w600))
          ..layout();
        tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
      }
      start += sweep;
    }
    if (type == 'donut') {
      canvas.drawCircle(
          center,
          radius * 0.55,
          Paint()
            ..color = dark ? const Color(0xFF191918) : const Color(0xFFFFFFFF));
    }
  }

  static double _xFor(int i, int n, Rect plot) =>
      n == 1 ? plot.center.dx : plot.left + plot.width * i / (n - 1);

  static String _fmtNum(num v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(1);
  }
}

/// chart_generate — ডুয়াল-ইঞ্জিন চার্ট জেনারেটর:
///   1. proot স্যান্ডবক্সে Python matplotlib (publication-grade 220 DPI)
///   2. Zero-dependency Flutter নেটিভ রেন্ডারার (অফলাইনেও তাৎক্ষণিক)
/// সফল হলে PNG সেভ করে marker সহ ফলাফল দেয়।
class ChartTool extends AgentTool {
  ChartTool({LinuxSandbox? sandbox, bool Function()? flutterRendererOnly})
      : _sandbox = sandbox ?? LinuxSandbox(),
        _flutterRendererOnly = flutterRendererOnly ?? (() => false);

  final LinuxSandbox _sandbox;
  final bool Function() _flutterRendererOnly;

  @override
  String get name => 'chart_generate';

  @override
  String get description =>
      'Generate a chart image (bar, grouped_bar, line, area, pie, donut, '
      'scatter) from data. Provide labels and one or more named series. '
      'The rendered PNG is shown inline to the user automatically.';

  @override
  ToolPermission get permission => ToolPermission.safe;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'type': {
            'type': 'string',
            'enum': kChartTypes,
            'description': 'chart type'
          },
          'title': {'type': 'string'},
          'labels': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': 'x-axis labels / pie slices'
          },
          'series': {
            'type': 'array',
            'items': {
              'type': 'object',
              'properties': {
                'name': {'type': 'string'},
                'values': {
                  'type': 'array',
                  'items': {'type': 'number'}
                }
              },
              'required': ['name', 'values']
            }
          },
          'dark': {'type': 'boolean', 'description': 'dark theme chart'},
          'data_labels': {'type': 'boolean', 'description': 'show value labels'},
        },
        'required': ['type', 'title', 'labels', 'series'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final type = '${args['type'] ?? 'bar'}';
    final title = '${args['title'] ?? 'Chart'}';
    final labels = [
      for (final l in (args['labels'] as List? ?? const [])) '$l',
    ];
    final series = [
      for (final s in (args['series'] as List? ?? const []))
        ChartSeries.fromJson((s as Map).cast<String, dynamic>()),
    ];
    final dark = args['dark'] == true;
    final dataLabels = args['data_labels'] != false;

    final error = validateChartData(
        type: type, labels: labels, series: series);
    if (error != null) return 'ERROR: $error';

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final baseDir = '${context.projectRoot}/.seekhunter/charts';
    Directory(baseDir).createSync(recursive: true);
    final outPath = '$baseDir/chart-$stamp.png';

    // ---- Engine 1: proot + matplotlib ----
    if (!_flutterRendererOnly()) {
      try {
        if (await _sandbox.isInstalled() && await _sandbox.packagesInstalled()) {
          final script = buildMatplotlibScript(
            type: type,
            title: title,
            labels: labels,
            series: series,
            dark: dark,
            dataLabels: dataLabels,
            outPath: '/workspace/.seekhunter/charts/${outPath.split('/').last}',
          );
          final pyFile =
              File('${(await _sandbox.sandboxDir()).path}/chart-$stamp.py');
          await pyFile.writeAsString(script);
          final bind = context.projectRoot;
          var code = await _sandbox.run(
            'python3 -c "import matplotlib" 2>/dev/null || '
            'pip install --quiet matplotlib',
            bindHostDir: bind,
            guestWorkingDir: '/workspace',
            timeout: const Duration(minutes: 3),
          );
          if (code == 0) {
            code = await _sandbox.run(
              'python3 /root/chart-$stamp.py',
              bindHostDir: bind,
              guestWorkingDir: '/workspace',
              extraBinds: {
                pyFile.path: '/root/chart-$stamp.py',
              },
              timeout: const Duration(minutes: 3),
            );
            if (code == 0 && File(outPath).existsSync()) {
              return _marker(outPath, type, title, 'matplotlib');
            }
          }
        }
      } catch (_) {
        // Engine 2-তে পড়ে যাই।
      }
    }

    // ---- Engine 2: Flutter নেটিভ রেন্ডারার ----
    await FlutterChartRenderer.renderToFile(
      type: type,
      title: title,
      labels: labels,
      series: series,
      dark: dark,
      dataLabels: dataLabels,
      outPath: outPath,
    );
    return _marker(outPath, type, title, 'flutter');
  }

  String _marker(String path, String type, String title, String engine) =>
      'CHART SAVED: $path (${File(path).lengthSync()} bytes) | '
      'type: $type | title: $title | engine: $engine';
}
