import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

/// Whether the passwordless OTP flow is creating a new account or signing in.
enum EmailOtpMode { login, register }

class EmailOtpSendResult {
  final int cooldownSeconds;
  const EmailOtpSendResult({required this.cooldownSeconds});
}

class EmailOtpVerifyResult {
  final String customToken;
  final String email;
  final bool isNewUser;

  const EmailOtpVerifyResult({
    required this.customToken,
    required this.email,
    required this.isNewUser,
  });
}

class EmailOtpException implements Exception {
  final String message;
  final String? code;
  final int? remainingSeconds;

  const EmailOtpException(
    this.message, {
    this.code,
    this.remainingSeconds,
  });

  @override
  String toString() => message;
}

/// Client facade for the Cloud Functions passwordless 6-digit Email OTP flow
/// (`sendEmailOtp` and `verifyEmailOtp`).
class EmailOtpService {
  static const defaultBaseUrl = String.fromEnvironment(
    'OTP_BASE_URL',
    defaultValue: 'https://us-central1-scoreboard-b978a.cloudfunctions.net',
  );

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _otpRegex = RegExp(r'^\d{6}$');

  final http.Client? _client;
  final String baseUrl;

  EmailOtpService({
    http.Client? client,
    String? baseUrl,
  })  : _client = client,
        baseUrl = (baseUrl ?? defaultBaseUrl).replaceAll(RegExp(r'/+$'), '');

  static bool isValidEmail(String email) => _emailRegex.hasMatch(email.trim());
  static bool isValidOtp(String otp) => _otpRegex.hasMatch(otp.trim());

  /// Requests a 6-digit verification code for [email].
  /// Checks account registration rules according to [mode].
  Future<EmailOtpSendResult> sendOtp({
    required String email,
    required EmailOtpMode mode,
  }) async {
    final normalized = email.trim().toLowerCase();
    if (!isValidEmail(normalized)) {
      throw const EmailOtpException(
        'Enter a valid email address',
        code: 'invalid-email',
      );
    }

    final data = await _postJson('/sendEmailOtp', {
      'email': normalized,
      'mode': mode.name,
    });
    return EmailOtpSendResult(
      cooldownSeconds: (data['cooldownSeconds'] as num?)?.toInt() ?? 60,
    );
  }

  /// Verifies the 6-digit [otp] for [email] and returns a Firebase custom token.
  Future<EmailOtpVerifyResult> verifyOtp({
    required String email,
    required String otp,
    required EmailOtpMode mode,
    String? displayName,
  }) async {
    final normalized = email.trim().toLowerCase();
    final trimmedOtp = otp.trim();
    if (!isValidEmail(normalized)) {
      throw const EmailOtpException(
        'Enter a valid email address',
        code: 'invalid-email',
      );
    }
    if (!isValidOtp(trimmedOtp)) {
      throw const EmailOtpException(
        'Enter the 6-digit verification code',
        code: 'invalid-otp',
      );
    }

    final body = <String, dynamic>{
      'email': normalized,
      'otp': trimmedOtp,
      'mode': mode.name,
    };
    final name = displayName?.trim() ?? '';
    if (name.isNotEmpty) {
      body['displayName'] = name;
    }

    final data = await _postJson('/verifyEmailOtp', body);
    final token = data['customToken'] as String?;
    if (token == null || token.isEmpty) {
      throw const EmailOtpException('Invalid server response (missing token)');
    }
    return EmailOtpVerifyResult(
      customToken: token,
      email: (data['email'] as String?) ?? normalized,
      isNewUser: (data['isNewUser'] as bool?) ?? false,
    );
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> payload,
  ) async {
    final ownedClient = _client == null;
    final client = _client ?? http.Client();
    try {
      final res = await client
          .post(
            Uri.parse('$baseUrl$path'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 15));

      Map<String, dynamic>? decoded;
      try {
        final raw = jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {}

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return decoded ?? <String, dynamic>{};
      }

      if (decoded != null && decoded['error'] is String) {
        throw EmailOtpException(
          decoded['error'] as String,
          code: decoded['code'] as String?,
          remainingSeconds: (decoded['remainingSeconds'] as num?)?.toInt(),
        );
      }

      if (res.statusCode == 404) {
        throw const EmailOtpException(
          'OTP backend endpoint not found — deploy Firebase Cloud Functions first',
          code: 'not-deployed',
        );
      }

      throw EmailOtpException(
        'OTP request failed (HTTP ${res.statusCode})',
        code: 'http-${res.statusCode}',
      );
    } on EmailOtpException {
      rethrow;
    } on TimeoutException {
      throw const EmailOtpException(
        'Request timed out — check your internet connection',
        code: 'timeout',
      );
    } catch (e) {
      throw EmailOtpException(
        'Unable to reach OTP service: $e',
        code: 'network-error',
      );
    } finally {
      if (ownedClient) client.close();
    }
  }
}
