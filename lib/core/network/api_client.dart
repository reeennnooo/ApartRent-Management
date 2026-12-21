import 'dart:convert';

import 'package:dio/dio.dart';

class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.responseData,
  });

  final String message;
  final int? statusCode;
  final Object? responseData;

  @override
  String toString() => statusCode != null ? '[$statusCode] $message' : message;
}

/// Centralized HTTP client prepared for both Midtrans Core API and future
/// REST API + PostgreSQL backend integration.
class ApiClient {
  ApiClient({Dio? dio, String baseUrl = '', String? bearerToken})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 20),
              headers: {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
                if (bearerToken != null && bearerToken.isNotEmpty)
                  'Authorization': 'Bearer $bearerToken',
              },
            ),
          );

  final Dio _dio;

  void configure({required String baseUrl, String? bearerToken}) {
    _dio.options.baseUrl = baseUrl;
    if (bearerToken != null && bearerToken.isNotEmpty) {
      _dio.options.headers['Authorization'] = 'Bearer $bearerToken';
    } else {
      _dio.options.headers.remove('Authorization');
    }
  }

  static String basicAuthHeader(String username, [String password = '']) {
    final encoded = base64Encode(utf8.encode('$username:$password'));
    return 'Basic $encoded';
  }

  Future<Map<String, dynamic>> getJson(
    String urlOrPath, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        urlOrPath,
        queryParameters: queryParameters,
        options: Options(headers: headers),
      );
      return _normalizeMap(response.data);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Map<String, dynamic>> postJson(
    String urlOrPath, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? headers,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        urlOrPath,
        data: body,
        options: Options(headers: headers),
      );
      return _normalizeMap(response.data);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Map<String, dynamic>> putJson(
    String urlOrPath, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? headers,
  }) async {
    try {
      final response = await _dio.put<dynamic>(
        urlOrPath,
        data: body,
        options: Options(headers: headers),
      );
      return _normalizeMap(response.data);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> delete(String urlOrPath, {Map<String, dynamic>? headers}) async {
    try {
      await _dio.delete<dynamic>(urlOrPath, options: Options(headers: headers));
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Map<String, dynamic> _normalizeMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) {
      return data.map((k, v) => MapEntry(k.toString(), v));
    }
    if (data is String && data.trim().isNotEmpty) {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) return decoded;
    }
    return <String, dynamic>{};
  }

  ApiException _mapDioError(DioException e) {
    final statusCode = e.response?.statusCode;
    final data = e.response?.data;
    String message = e.message ?? 'Terjadi kesalahan jaringan.';
    if (data is Map && data['status_message'] != null) {
      message = data['status_message'].toString();
    } else if (data is Map && data['message'] != null) {
      message = data['message'].toString();
    } else if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      message = 'Koneksi ke server habis waktu (timeout).';
    } else if (e.type == DioExceptionType.connectionError) {
      message = 'Tidak dapat terhubung ke server. Periksa koneksi internet.';
    }
    return ApiException(
      message: message,
      statusCode: statusCode,
      responseData: data,
    );
  }
}
