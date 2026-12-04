import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import '../models/test_entry.dart';
import '../models/test_result.dart';
import '../models/chat_message.dart';

// A file picked by the user (name + raw bytes) to send to the server
class AnalysisFile {
  final String name;
  final Uint8List bytes;

  AnalysisFile(this.name, this.bytes);
}

// A value the user typed by hand, like Glucose 95 mg/dL
class TypedValue {
  final String name;
  final String value;
  final String unit;

  TypedValue({required this.name, required this.value, required this.unit});

  Map<String, String> toJson() => {'name': name, 'value': value, 'unit': unit};
}

// What we get back from the server after analysis
class AnalysisResult {
  final TestResultAnalysis analysis;
  final List<TestValue> values;

  AnalysisResult(this.analysis, this.values);
}

// Talks to our Node.js server (server/index.js)
class ApiService {
  final Dio _dio;
  // Server address. Can be changed with --dart-define=API_BASE_URL=...
  static String get defaultBaseUrl {
    const configuredUrl = String.fromEnvironment('API_BASE_URL');
    if (configuredUrl.isNotEmpty) return configuredUrl;
    // The android emulator can't use localhost, 10.0.2.2 points to the computer
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000';
    }
    return 'http://localhost:3000';
  }

  ApiService({Dio? client, String? baseUrl})
      : _dio = client ??
            Dio(BaseOptions(
              baseUrl: baseUrl ?? defaultBaseUrl,
              // long timeouts because the AI model can be slow
              connectTimeout: const Duration(seconds: 30),
              receiveTimeout: const Duration(minutes: 4),
            ));

  void dispose() => _dio.close(force: true);

  // Ask the chat assistant a question about the user's saved tests
  Future<String> chat({
    required String question,
    required List<TestEntry> analyses,
    required List<ChatMessage> history,
  }) async {
    try {
      final response = await _dio.post(
        '/api/chat/recommendations',
        data: {
          // we send the question, the previous messages and the analyzed tests
          'question': question,
          'history': history.map((message) => message.toApiJson()).toList(),
          'analyses': analyses
              .map((entry) => {
                    'testName': entry.testName,
                    'createdAt': entry.createdAt.toIso8601String(),
                    'description': entry.description,
                    'values':
                        entry.values.map((value) => value.toJson()).toList(),
                    'analysis': entry.analysis!.toJson(),
                  })
              .toList(),
        },
        options: Options(receiveTimeout: const Duration(minutes: 4)),
      );
      final data = response.data as Map<String, dynamic>;
      return data['message'] as String;
    } on DioException catch (e) {
      throw _requestError(
        e,
        connection:
            'Cannot reach the AI server. Start it on your Mac and try again.',
        timeout: 'The AI response timed out. Check Ollama and try again.',
        fallback: 'The AI could not answer. Please try again.',
      );
    }
  }

  // Upload the files and typed values to the server and get the analysis back
  Future<AnalysisResult> analyze({
    required String testEntryId,
    required String testName,
    required String description,
    required List<AnalysisFile> files,
    required List<TypedValue> typedValues,
  }) async {
    // multipart form so we can send files and text together
    final formData = FormData.fromMap({
      'testEntryId': testEntryId,
      'testName': testName,
      'description': description,
      'values': jsonEncode(typedValues.map((v) => v.toJson()).toList()),
      'files': [
        for (final file in files)
          MultipartFile.fromBytes(
            file.bytes,
            filename: file.name,
            contentType: DioMediaType.parse(_mimeTypeFor(file.name)),
          ),
      ],
    });

    try {
      final response = await _dio.post(
        '/api/analysis/analyze-files',
        data: formData,
        options: Options(
          contentType: 'multipart/form-data',
          sendTimeout: const Duration(minutes: 2),
          receiveTimeout: const Duration(minutes: 4),
        ),
      );

      final data = response.data as Map<String, dynamic>;
      // give each value an id based on the test id and its position
      final values = (data['values'] as List? ?? [])
          .asMap()
          .entries
          .map((e) => TestValue.fromJson({
                ...(e.value as Map<String, dynamic>),
                'id': '${testEntryId}_${e.key}',
              }))
          .toList();
      return AnalysisResult(TestResultAnalysis.fromJson(data), values);
    } on DioException catch (e) {
      throw _requestError(
        e,
        connection:
            'Cannot reach the analysis server. Start the server on your Mac and check API_BASE_URL.',
        timeout:
            'Analysis timed out. Check Ollama on your Mac, then try again.',
        fallback: 'Analysis failed. Please try again.',
      );
    }
  }

  // Turns a Dio error into a clear message for the user
  static Exception _requestError(
    DioException error, {
    required String connection,
    required String timeout,
    required String fallback,
  }) {
    // if the server sent its own error message, use it
    final body = error.response?.data;
    final message = body is Map ? body['error'] : null;
    if (message is String) return Exception(message);
    return Exception(switch (error.type) {
      DioExceptionType.connectionError => connection,
      DioExceptionType.receiveTimeout ||
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout =>
        timeout,
      _ => fallback,
    });
  }

  // Guess the file type from its extension
  static String _mimeTypeFor(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.png')) return 'image/png';
    return 'image/jpeg';
  }
}
