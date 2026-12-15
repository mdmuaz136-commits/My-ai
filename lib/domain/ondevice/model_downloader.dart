import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// M9 (§12): অন-ডিভাইস মডেল ডাউনলোডার — GGUF ফাইল dio দিয়ে নামায়,
/// প্রগ্রেস দেখায়, pause → Range resume, delete। ফাইল থাকে
/// `<app-docs>/models/`-এ।
class ModelDownloadState {
  const ModelDownloadState({
    this.received = 0,
    this.total,
    this.paused = false,
    this.error,
    this.done = false,
  });

  final int received;
  final int? total;
  final bool paused;
  final String? error;
  final bool done;

  double? get progress =>
      total == null || total == 0 ? null : received / total!;

  ModelDownloadState copyWith({
    int? received,
    int? total,
    bool? paused,
    String? error,
    bool? done,
  }) {
    return ModelDownloadState(
      received: received ?? this.received,
      total: total ?? this.total,
      paused: paused ?? this.paused,
      error: error,
      done: done ?? this.done,
    );
  }
}

class ModelDownloader {
  ModelDownloader({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;
  CancelToken? _cancel;
  bool _paused = false;

  Future<Directory> modelsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/models');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<List<FileSystemEntity>> listDownloaded() async {
    final dir = await modelsDir();
    return dir
        .listSync()
        .where((e) => e.path.endsWith('.gguf') && e is File)
        .toList();
  }

  Future<int> usedBytes() async {
    final files = await listDownloaded();
    var sum = 0;
    for (final f in files) {
      sum += await File(f.path).length();
    }
    return sum;
  }

  Future<void> delete(String path) async {
    final f = File(path);
    if (f.existsSync()) await f.delete();
  }

  /// ডাউনলোড চালায়; প্রতি চাঙ্কে [onProgress] কল করে। pause() দিলে
  /// সংযোগ বন্ধ করে রিসিভড-বাইট রাখে, resume() আবার Range দিয়ে শুরু করে।
  Future<void> download({
    required String url,
    required String fileName,
    required void Function(ModelDownloadState) onProgress,
  }) async {
    final dir = await modelsDir();
    final target = File('${dir.path}/$fileName');
    var received = target.existsSync() ? await target.length() : 0;

    _paused = false;
    _cancel = CancelToken();

    while (true) {
      try {
        final headers = <String, String>{
          if (received > 0) 'Range': 'bytes=$received-',
        };
        final res = await _dio.get<ResponseBody>(
          url,
          options: Options(
            headers: headers,
            responseType: ResponseType.stream,
            followRedirects: true,
          ),
          cancelToken: _cancel,
        );
        final totalHeader = int.tryParse(
            res.headers.value('content-length') ?? '') ??
            (res.statusCode == 206 ? null : null);
        final total = totalHeader == null ? null : received + totalHeader;
        final sink = target.openWrite(mode: FileMode.append);
        try {
          await for (final chunk in res.data!.stream) {
            if (_paused) break;
            sink.add(chunk);
            received += chunk.length;
            onProgress(ModelDownloadState(received: received, total: total));
          }
        } finally {
          await sink.flush();
          await sink.close();
        }
        if (_paused) {
          onProgress(ModelDownloadState(
              received: received, total: total, paused: true));
          return;
        }
        onProgress(ModelDownloadState(received: received, total: total, done: true));
        return;
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) {
          onProgress(ModelDownloadState(
              received: received, paused: true));
          return;
        }
        onProgress(ModelDownloadState(received: received, error: e.message));
        return;
      } catch (e) {
        onProgress(ModelDownloadState(received: received, error: e.toString()));
        return;
      }
    }
  }

  void pause() => _paused = true;

  void cancel() => _cancel?.cancel();
}

final modelDownloaderProvider = Provider<ModelDownloader>((ref) => ModelDownloader());
