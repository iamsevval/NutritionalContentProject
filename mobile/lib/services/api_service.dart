import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiService {
  static const String _rawServerUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://10.0.2.2:8000/',
  );

  static String get serverUrl =>
      _rawServerUrl.endsWith('/') ? _rawServerUrl : '$_rawServerUrl/';

  static const Duration _defaultTimeout = Duration(seconds: 15);
  static const Duration _uploadTimeout = Duration(seconds: 45);

  static const String _tokenKey = 'auth_token';
  static const String _userIdKey = 'user_id';
  static const String _usernameKey = 'username';

  static Uri _uri(String path) {
    final cleanPath = path.startsWith('/') ? path.substring(1) : path;
    return Uri.parse('$serverUrl$cleanPath');
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  static Future<int?> getUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_userIdKey);
  }

  static Future<String?> getUsername() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_usernameKey);
  }

  static Future<void> saveSession({
    required String token,
    required int userId,
    required String username,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setInt(_userIdKey, userId);
    await prefs.setString(_usernameKey, username);
  }

  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userIdKey);
    await prefs.remove(_usernameKey);
  }

  static Future<Map<String, String>> _headers({bool json = true}) async {
    final headers = <String, String>{};
    if (json) {
      headers['Content-Type'] = 'application/json';
    }
    final token = await getToken();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Token $token';
    }
    return headers;
  }

  static Map<String, dynamic> _decodeResponse(http.Response response) {
    Map<String, dynamic> body = {};
    if (response.body.isNotEmpty) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        body = decoded;
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    final errorMsg =
        body['mesaj']?.toString() ??
        body['detail']?.toString() ??
        'Sunucu Hatası: ${response.statusCode}';
    throw ApiException(errorMsg, statusCode: response.statusCode);
  }

  static Future<Map<String, dynamic>> login(
    String username,
    String password,
  ) async {
    try {
      final response = await http
          .post(
            _uri('login/'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'username': username, 'password': password}),
          )
          .timeout(_defaultTimeout);

      final result = _decodeResponse(response);
      if (result['token'] != null && result['user_id'] != null) {
        await saveSession(
          token: result['token'].toString(),
          userId: result['user_id'] as int,
          username: (result['username'] ?? username).toString(),
        );
      }
      return result;
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Bağlantı Hatası: $e');
    }
  }

  static Future<Map<String, dynamic>> register(
    String username,
    String password, {
    String allergies = '',
    String diseases = '',
  }) async {
    try {
      final response = await http
          .post(
            _uri('register/'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'username': username,
              'password': password,
              'allergies': allergies,
              'diseases': diseases,
            }),
          )
          .timeout(_defaultTimeout);

      final result = _decodeResponse(response);
      if (result['token'] != null && result['user_id'] != null) {
        await saveSession(
          token: result['token'].toString(),
          userId: result['user_id'] as int,
          username: (result['username'] ?? username).toString(),
        );
      }
      return result;
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Bağlantı Hatası: $e');
    }
  }

  static Future<void> logout() async {
    try {
      final headers = await _headers();
      await http
          .post(_uri('logout/'), headers: headers)
          .timeout(_defaultTimeout);
    } catch (_) {
      // Sunucuya ulaşılamasa bile yerel oturumu temizle
    } finally {
      await clearSession();
    }
  }

  static Future<Map<String, dynamic>> getProfile() async {
    final headers = await _headers();
    final response = await http
        .get(_uri('profile/'), headers: headers)
        .timeout(_defaultTimeout);
    return _decodeResponse(response);
  }

  static Future<Map<String, dynamic>> updateProfile({
    required String allergies,
    required String diseases,
  }) async {
    final headers = await _headers();
    final response = await http
        .post(
          _uri('profile/'),
          headers: headers,
          body: jsonEncode({'allergies': allergies, 'diseases': diseases}),
        )
        .timeout(_defaultTimeout);
    return _decodeResponse(response);
  }

  static Future<Map<String, dynamic>> getHistory() async {
    final headers = await _headers();
    final response = await http
        .get(_uri('history/'), headers: headers)
        .timeout(_defaultTimeout);
    return _decodeResponse(response);
  }

  static Future<Map<String, dynamic>> getPopularProducts() async {
    final headers = await _headers();
    final userId = await getUserId();
    final query = userId != null ? '?user_id=$userId' : '';
    final response = await http
        .get(_uri('products/popular/$query'), headers: headers)
        .timeout(_defaultTimeout);
    return _decodeResponse(response);
  }

  static Future<Map<String, dynamic>> uploadImage(File imageFile) async {
    try {
      final headers = await _headers(json: false);
      final request = http.MultipartRequest('POST', _uri('upload/'));
      request.headers.addAll(headers);
      request.files.add(
        await http.MultipartFile.fromPath('file', imageFile.path),
      );

      final streamed = await request.send().timeout(_uploadTimeout);
      final response = await http.Response.fromStream(streamed);
      return _decodeResponse(response);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Bağlantı Hatası: $e');
    }
  }

  static Future<Map<String, dynamic>> sendBarcode(String barcode) async {
    try {
      final headers = await _headers();
      final response = await http
          .post(
            _uri('barcode/'),
            headers: headers,
            body: jsonEncode({'barcode': barcode}),
          )
          .timeout(_defaultTimeout);

      if (response.statusCode == 404) {
        throw ApiException('Ürün bulunamadı.', statusCode: 404);
      }
      return _decodeResponse(response);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Hata: $e');
    }
  }
}
