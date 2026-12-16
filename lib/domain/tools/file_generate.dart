import 'dart:io';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/services.dart' show rootBundle;

import 'file_tools.dart';
import 'tool.dart';

/// file_generate — মডেল থেকে ফাইল তৈরি (PDF/Markdown/CSV/HTML/JSON/TXT)।
/// PDF-এ NotoSansBengali ফন্ট বান্ডেল করা, তাই বাংলা পিডিএফ পরিষ্কার রেন্ডার হয়।
class FileGenerateTool extends AgentTool {
  @override
  String get name => 'file_generate';

  @override
  String get description =>
      'Generate a downloadable file for the user. Supported formats: pdf, '
      'md, csv, html, json, txt. Use for documents, reports, notes, or any '
      'content the user wants as a file. Returns the absolute file path.';

  @override
  ToolPermission get permission => ToolPermission.ask;

  @override
  Map<String, dynamic> get parametersSchema => {
        'type': 'object',
        'properties': {
          'path': {
            'type': 'string',
            'description':
                'Relative file name with extension, e.g. report.pdf or notes.md',
          },
          'content': {
            'type': 'string',
            'description':
                'Full text content of the file (Markdown/CSV/HTML/JSON/TXT). '
                'For PDF: the document text; blank lines separate paragraphs.',
          },
          'title': {
            'type': 'string',
            'description': 'Optional document title (used in PDF header).',
          },
        },
        'required': ['path', 'content'],
      };

  @override
  Future<String> run(Map<String, dynamic> args, ToolContext context) async {
    final path = resolveInside(context.projectRoot, args['path'] as String);
    final content = args['content']?.toString() ?? '';
    final ext = path.toLowerCase().split('.').last;
    final file = File(path);
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }

    switch (ext) {
      case 'pdf':
        await _writePdf(file, content, args['title']?.toString());
        break;
      case 'md':
      case 'csv':
      case 'html':
      case 'json':
      case 'txt':
        file.writeAsStringSync(content);
        break;
      default:
        return 'ERROR: unsupported format ".$ext". '
            'Use pdf, md, csv, html, json, or txt.';
    }
    return 'FILE GENERATED: ${file.path} (${file.lengthSync()} bytes). '
        'Tell the user the file is ready to open or share.';
  }

  Future<void> _writePdf(File file, String content, String? title) =>
      writeStyledPdf(file, content, title: title);
}

/// শেয়ারড PDF রাইটার (file_generate ও research export দুজনেই ব্যবহার করে) —
/// NotoSansBengali বান্ডেল ফন্ট, তাই বাংলা পিডিএফ পরিষ্কার রেন্ডার হয়।
Future<File> writeStyledPdf(
  File file,
  String content, {
  String? title,
}) async {
    final doc = pw.Document();
    final fonts = await _loadFonts();
    final latin = fonts.$1;
    final bengali = fonts.$2;

    pw.TextStyle style(double size, {bool bold = false}) => pw.TextStyle(
          fontSize: size,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          fontFallback: [bengali],
          font: latin,
        );

    final paragraphs = content
        .split('\n')
        .map((l) => l.trimRight())
        .toList();

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(48),
      build: (ctx) => [
        if (title != null && title.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 12),
            child: pw.Text(title, style: style(20, bold: true)),
          ),
        for (final para in paragraphs)
          if (para.isEmpty)
            pw.SizedBox(height: 6)
          else
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Text(para, style: style(11)),
            ),
      ],
    ));

    await file.writeAsBytes(await doc.save());
    return file;
}

Future<(pw.Font, pw.Font)> _loadFonts() async {
  final latinData = await rootBundle.load('assets/fonts/Inter-Regular.ttf');
  final bengaliData = await rootBundle
      .load('assets/fonts/NotoSansBengali-Regular.ttf');
  return (pw.Font.ttf(latinData), pw.Font.ttf(bengaliData));
}
