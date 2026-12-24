import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:silsila_app/services/password_security_service.dart';

void main() {
  const password = 'CorrectHorseBatteryStaple!2026';
  final digest = sha1.convert(utf8.encode(password)).toString().toUpperCase();
  final prefix = digest.substring(0, 5);
  final suffix = digest.substring(5);

  test('requires a long mixed-character password', () {
    expect(PasswordSecurityService.isStrong(password), isTrue);
    expect(PasswordSecurityService.isStrong('Short1!'), isFalse);
    expect(PasswordSecurityService.isStrong('alllowercase123!'), isFalse);
  });

  test('sends only five SHA-1 prefix characters and rejects a breached password', () async {
    final service = PasswordSecurityService(
      client: MockClient((request) async {
        expect(request.url.host, 'api.pwnedpasswords.com');
        expect(request.url.path, '/range/$prefix');
        expect(request.url.path, isNot(contains(password)));
        expect(request.headers['Add-Padding'], 'true');
        return httpResponse('$suffix:7\nAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA:2');
      }),
    );

    await expectLater(service.ensureNotBreached(password), throwsArgumentError);
    service.close();
  });

  test('allows a strong password absent from the returned suffix list', () async {
    final service = PasswordSecurityService(
      client: MockClient((request) async {
        expect(request.url.path, '/range/$prefix');
        return httpResponse('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA:2');
      }),
    );

    await expectLater(service.ensureNotBreached(password), completes);
    service.close();
  });

  test('fails closed when the breach service is unavailable', () async {
    final service = PasswordSecurityService(
      client: MockClient((request) async => httpResponse('unavailable', 503)),
    );

    await expectLater(service.ensureNotBreached(password), throwsStateError);
    service.close();
  });
}

http.Response httpResponse(String body, [int statusCode = 200]) =>
    http.Response(body, statusCode);
