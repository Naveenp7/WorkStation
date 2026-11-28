import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'settings.dart';

class GeminiException implements Exception {
  final String message;
  GeminiException(this.message);
  @override
  String toString() => message;
}

class GeminiFunctionCall {
  final String name;
  final Map<String, dynamic> args;
  final String? id;
  GeminiFunctionCall(this.name, this.args, [this.id]);
}

class GeminiResult {
  final String text;
  final List<GeminiFunctionCall> calls;
  final Map<String, dynamic> rawContent; // model turn, replayed verbatim for tool loops
  GeminiResult(this.text, this.calls, this.rawContent);
}

/// Thin REST client for the Gemini API. All AI features go through here.
class GeminiService {
  final SettingsStore settings;
  GeminiService(this.settings);

  static const _base = 'https://generativelanguage.googleapis.com';
  static const _inlineLimit = 14 * 1024 * 1024;

  bool get ready => settings.hasKey;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'x-goog-api-key': settings.apiKey,
      };

  Future<GeminiResult> generate({
    required List<Map<String, dynamic>> contents,
    String? system,
    List<Map<String, dynamic>>? functions,
    Map<String, dynamic>? jsonSchema,
    double temperature = 0.6,
    int? maxTokens,
  }) async {
    if (!ready) {
      throw GeminiException('Add your Gemini API key in Settings to use AI features.');
    }
    final body = <String, dynamic>{
      'contents': contents,
      'generationConfig': {
        'temperature': temperature,
        if (maxTokens != null) 'maxOutputTokens': maxTokens,
        if (jsonSchema != null) 'responseMimeType': 'application/json',
        if (jsonSchema != null) 'responseSchema': jsonSchema,
      },
      if (system != null) 'systemInstruction': {
        'parts': [
          {'text': system}
        ]
      },
      if (functions != null && functions.isNotEmpty)
        'tools': [
          {'functionDeclarations': functions}
        ],
    };

    final uri = Uri.parse('$_base/v1beta/models/${settings.model}:generateContent');
    http.Response res;
    try {
      res = await http
          .post(uri, headers: _headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 120));
    } on SocketException {
      throw GeminiException('No internet connection. AI features need internet; everything else works offline.');
    } on TimeoutException {
      throw GeminiException('The AI request timed out. Please try again.');
    } on http.ClientException catch (e) {
      throw GeminiException('Network error: ${e.message}');
    }

    if (res.statusCode != 200) throw GeminiException(_explain(res));

    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final candidates = data['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      final reason = data['promptFeedback']?['blockReason'];
      throw GeminiException(reason != null ? 'Request blocked: $reason' : 'The AI returned no answer.');
    }
    final cand = candidates.first as Map<String, dynamic>;
    final content = Map<String, dynamic>.from(cand['content'] ?? {'role': 'model', 'parts': []});
    content['role'] = 'model';
    final parts = (content['parts'] as List?) ?? [];
    final buf = StringBuffer();
    final calls = <GeminiFunctionCall>[];
    for (final p in parts) {
      final part = p as Map<String, dynamic>;
      if (part['thought'] == true) continue;
      if (part['text'] is String) buf.write(part['text']);
      if (part['functionCall'] is Map) {
        final fc = part['functionCall'] as Map;
        calls.add(GeminiFunctionCall(
            fc['name'] as String, Map<String, dynamic>.from((fc['args'] as Map?) ?? {}), fc['id'] as String?));
      }
    }
    final text = buf.toString().trim();
    if (text.isEmpty && calls.isEmpty) {
      final finish = cand['finishReason'];
      if (finish == 'SAFETY') throw GeminiException('The response was blocked by safety filters.');
      if (finish == 'MAX_TOKENS') throw GeminiException('The response was cut off. Try a shorter request.');
    }
    return GeminiResult(text, calls, content);
  }

  String _explain(http.Response res) {
    String detail = '';
    try {
      final j = jsonDecode(res.body);
      detail = j['error']?['message']?.toString() ?? '';
    } catch (_) {}
    switch (res.statusCode) {
      case 400:
        if (detail.toLowerCase().contains('api key')) return 'Your Gemini API key is invalid. Check it in Settings.';
        return 'AI request error: $detail';
      case 401:
      case 403:
        return 'Gemini rejected the API key (${res.statusCode}). Check it in Settings. $detail';
      case 404:
        return 'Model "${settings.model}" was not found for this API key. $detail';
      case 429:
        return 'Gemini rate limit reached. Wait a moment and try again.';
      case 500:
      case 503:
        return 'Gemini is temporarily unavailable. Try again shortly.';
      default:
        return 'AI error ${res.statusCode}: $detail';
    }
  }

  static Map<String, dynamic> userText(String text) => {
        'role': 'user',
        'parts': [
          {'text': text}
        ]
      };

  Future<String> ask(String prompt, {String? system, double temperature = 0.6}) async {
    final r = await generate(contents: [userText(prompt)], system: system, temperature: temperature);
    return r.text;
  }

  /// Returns decoded JSON that follows [schema].
  Future<dynamic> askJson(String prompt, Map<String, dynamic> schema, {String? system, double temperature = 0.3}) async {
    final r = await generate(
        contents: [userText(prompt)], system: system, jsonSchema: schema, temperature: temperature);
    return _parseJson(r.text);
  }

  static dynamic _parseJson(String text) {
    var t = text.trim();
    if (t.startsWith('```')) {
      t = t.replaceFirst(RegExp(r'^```(json)?'), '').replaceFirst(RegExp(r'```$'), '').trim();
    }
    try {
      return jsonDecode(t);
    } catch (_) {
      throw GeminiException('The AI returned an unexpected format. Please try again.');
    }
  }

  /// Sends a file (image, audio, pdf, …) with a prompt. Large files go
  /// through the Gemini Files API automatically.
  Future<String> askWithFile(String prompt, String path, String mime,
      {String? system, Map<String, dynamic>? jsonSchema}) async {
    final file = File(path);
    if (!file.existsSync()) throw GeminiException('File not found on device.');
    final bytes = await file.readAsBytes();
    Map<String, dynamic> filePart;
    if (bytes.length <= _inlineLimit) {
      filePart = {
        'inlineData': {'mimeType': mime, 'data': base64Encode(bytes)}
      };
    } else {
      final uri = await _upload(bytes, mime, file.uri.pathSegments.last);
      filePart = {
        'fileData': {'mimeType': mime, 'fileUri': uri}
      };
    }
    final r = await generate(
      contents: [
        {
          'role': 'user',
          'parts': [
            filePart,
            {'text': prompt}
          ]
        }
      ],
      system: system,
      jsonSchema: jsonSchema,
      temperature: 0.3,
    );
    return r.text;
  }

  Future<dynamic> askJsonWithFile(String prompt, String path, String mime, Map<String, dynamic> schema,
      {String? system}) async {
    final t = await askWithFile(prompt, path, mime, system: system, jsonSchema: schema);
    return _parseJson(t);
  }

  Future<String> _upload(Uint8List bytes, String mime, String name) async {
    final start = await http.post(
      Uri.parse('$_base/upload/v1beta/files'),
      headers: {
        'x-goog-api-key': settings.apiKey,
        'X-Goog-Upload-Protocol': 'resumable',
        'X-Goog-Upload-Command': 'start',
        'X-Goog-Upload-Header-Content-Length': '${bytes.length}',
        'X-Goog-Upload-Header-Content-Type': mime,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'file': {'display_name': name}
      }),
    );
    final uploadUrl = start.headers['x-goog-upload-url'];
    if (start.statusCode != 200 || uploadUrl == null) {
      throw GeminiException('File upload failed to start (${start.statusCode}).');
    }
    final up = await http
        .post(Uri.parse(uploadUrl),
            headers: {
              'Content-Length': '${bytes.length}',
              'X-Goog-Upload-Offset': '0',
              'X-Goog-Upload-Command': 'upload, finalize',
            },
            body: bytes)
        .timeout(const Duration(minutes: 5));
    if (up.statusCode != 200) throw GeminiException('File upload failed (${up.statusCode}).');
    final info = jsonDecode(up.body)['file'] as Map<String, dynamic>;
    var state = info['state'];
    final fileName = info['name'];
    var tries = 0;
    while (state == 'PROCESSING' && tries < 30) {
      await Future.delayed(const Duration(seconds: 2));
      final g = await http.get(Uri.parse('$_base/v1beta/$fileName'), headers: _headers);
      if (g.statusCode == 200) state = jsonDecode(g.body)['state'];
      tries++;
    }
    if (state == 'FAILED') throw GeminiException('Gemini could not process this file.');
    return info['uri'] as String;
  }

  Future<String> testConnection() async {
    final r = await ask('Reply with exactly: Connected', temperature: 0);
    return r;
  }
}
