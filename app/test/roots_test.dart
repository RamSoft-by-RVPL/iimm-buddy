import 'dart:io';

import 'package:attendance_planner/roots.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the bundled root is a certificate the phone can load', () {
    expect(() => collegeTrust(), returnsNormally);
    expect(() => collegeTrust(systemRoots: false), returnsNormally);
    expect(
        () => SecurityContext(withTrustedRoots: false)
            .setTrustedCertificatesBytes('not a certificate'.codeUnits),
        throwsA(isA<TlsException>()));
  });
}
