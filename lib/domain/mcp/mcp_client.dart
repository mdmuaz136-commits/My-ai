import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/logger.dart';

/// MCP (Model Context Protocol) ক্লায়েন্ট — remote Streamable HTTP সার্ভার (§6.3)।
/// JSON-RPC 2.0 ওভার HTTP POST।
class McpClient {
  McpClient({
    required this.name,
    required this.endpointUrl,
    this.authHeader,
    Dio? dio,
  }) : _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = endpointUrl
      ..headers['Accept'] = 'application/json, text/event-stream'
      ..headers['Content-Type'] = 'application/json'
      ..connectTimeout = const Duration(seconds: 15);
    if (authHeader != null) {
      _dio.options.headers['Authorization'] = authHeader;
    }
  }

  final String name;
  final String endpointUrl;
  final String? authHeader;
  final Dio _dio;
  int _nextId = 1;

  Future<Map<String, dynamic>> _rpc(String method, Map<String, dynamic>? params) async {
    final id = _nextId++;
    final res = await _dio.post<dynamic>(
      '',
      data: {
        'jsonrpc': '2.0',
        'id': id,
        'method': method,
        if (params != null) 'params': params,
      },
    );
    dynamic data = res.data;
    // কিছু সার্ভার SSE আকারে উত্তর দেয় — `data:` লাইন বের করা।
    if (data is String) {
      final match =
          RegExp(r'data:\s*(\{.*\})', multiLine: true).firstMatch(data);
      if (match != null) data = jsonDecode(match.group(1)!);
    }
    if (data is! Map<String, dynamic>) {
      throw Exception('MCP: unexpected response for $method');
    }
    if (data['error'] != null) {
      throw Exception('MCP error: ${data['error']}');
    }
    return data['result'] as Map<String, dynamic>? ?? {};
  }

  Future<void> initialize() async {
    await _rpc('initialize', {
      'protocolVersion': '2025-03-26',
      'capabilities': {},
      'clientInfo': {'name': 'seek-hunter', 'version': '0.1.0'},
    });
    await _rpc('notifications/initialized', null);
  }

  Future<List<McpToolInfo>> listTools() async {
    final result = await _rpc('tools/list', null);
    final tools = result['tools'] as List? ?? [];
    return [
      for (final t in tools)
        if (t is Map<String, dynamic>)
          McpToolInfo(
            name: t['name'] as String,
            description: t['description'] as String? ?? '',
            inputSchema:
                (t['inputSchema'] as Map<String, dynamic>?) ?? const {},
          ),
    ];
  }

  Future<String> callTool(String toolName, Map<String, dynamic> args) async {
    final result = await _rpc('tools/call', {
      'name': toolName,
      'arguments': args,
    });
    final content = result['content'] as List? ?? [];
    return [
      for (final c in content)
        if (c is Map<String, dynamic> && c['text'] is String) c['text'],
    ].join('\n');
  }

  void dispose() => _dio.close();
}

class McpToolInfo {
  const McpToolInfo({
    required this.name,
    required this.description,
    required this.inputSchema,
  });

  final String name;
  final String description;
  final Map<String, dynamic> inputSchema;
}

/// সেভ করা MCP সার্ভার তালিকা (settings টেবিলে JSON আকারে)।
/// key: 'mcp_servers' → [{"name":…,"url":…,"auth":…}]
class McpRegistry {
  McpRegistry(this._readAll, this._writeAll);

  final Future<String?> Function() _readAll;
  final Future<void> Function(String) _writeAll;

  Future<List<McpServerConfig>> list() async {
    final raw = await _readAll();
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return [
        for (final e in list)
          if (e is Map<String, dynamic>)
            McpServerConfig(
              name: e['name'] as String,
              url: e['url'] as String,
              authHeader: e['auth'] as String?,
            ),
      ];
    } catch (e) {
      AppLog.e('mcp-registry', e);
      return [];
    }
  }

  Future<void> add(McpServerConfig config) async {
    final all = await list()..add(config);
    await _writeAll(jsonEncode([for (final s in all) s.toJson()]));
  }

  Future<void> remove(String name) async {
    final all = await list()..removeWhere((s) => s.name == name);
    await _writeAll(jsonEncode([for (final s in all) s.toJson()]));
  }
}

class McpServerConfig {
  const McpServerConfig({required this.name, required this.url, this.authHeader});

  final String name;
  final String url;
  final String? authHeader;

  Map<String, dynamic> toJson() =>
      {'name': name, 'url': url, if (authHeader != null) 'auth': authHeader};
}
