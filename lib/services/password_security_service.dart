import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// Free breached-password check using HIBP's k-anonymity range API.
///
/// Only the first five hexadecimal characters of the SHA-1 digest leave the
/// device. The password and complete digest are never transmitted.\n/// This check is defense-in-depth; Supabase remains responsible for server auth.
class PasswordSecurityService {
  PasswordSecurityService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  static bool isStrong(String value) {
    return value.length >= 12 &&
        RegExp(r'[A-Z]').hasMatch(value) &&
        RegExp(r'[a-z]').hasMatch(value) &&
        RegExp(r'[0-9]').hasMatch(value) &&
        RegExp(r'[^A-Za-z0-9]').hasMatch(value);
  }

  Future<void> ensureNotBreached(String password) async {
    if (!isStrong(password)) {
      throw ArgumentError(
        'كلمة المرور يجب أن تكون 12 حرفًا على الأقل، '
        'وتحتوي على حرف كبير وصغير ورقم ورمز.',
      );
    }

    final digest = sha1.convert(utf8.encode(password)).toString().toUpperCase();
    final prefix = digest.substring(0, 5);
    final suffix = digest.substring(5);

    final response = await _client
        .get(
          Uri.https('api.pwnedpasswords.com', '/range/$prefix'),
          headers: const {
            'Add-Padding': 'true',
            'User-Agent': 'Silsila-Password-Security/1.0',
          },
        )
        .timeout(const Duration(seconds: 8));

    if (response.statusCode != 200) {
      throw StateError(
        'تعذر التحقق الأمني من كلمة المرور حاليًا. '
        'تأكد من الاتصال بالإنترنت ثم أعد المحاولة.',
      );
    }

    for (final line in const LineSplitter().convert(response.body)) {
      final separator = line.indexOf(':');
      if (separator <= 0) continue;
      final returnedSuffix = line.substring(0, separator).trim().toUpperCase();
      final count = int.tryParse(line.substring(separator + 1).trim()) ?? 0;
      if (returnedSuffix == suffix && count > 0) {
        throw ArgumentError(
          'كلمة المرور دي ظهرت في تسريبات بيانات سابقة. '
          'اختار كلمة مرور مختلفة تمامًا.',
        );
      }
    }
  }

  void close() => _client.close();
}
