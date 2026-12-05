import 'package:flutter_test/flutter_test.dart';
import 'package:trackit_mobile2/links.dart';

void main() {
  final site = Uri.parse('https://example.org');
  test('accepts TrackIt links', () {
    for (final path in ['/join/123.signature', '/reset-password?token=test']) {
      expect(canImport(site, site.resolve(path)), isTrue);
    }
  });
  test('rejects other origins and unrelated paths', () {
    for (final url in ['http://example.org/join/x','https://example.org.evil.org/join/x',
      'https://example.org:8443/join/x','https://example.org/api/account','/join/x']) {
      expect(canImport(site, Uri.parse(url)), isFalse);
    }
  });
}
