import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/util/channel.dart';

void main() {
  test('parseHost', () {
    expect(parseHost('localhost')!.host, 'localhost');
    expect(parseHost(' 10.0.0.2:8081 ')!.port, 8081);
    expect(parseHost('localhost:80')!.port, 80);
    expect(parseHost('http://localhost:80')!.port, 80);
    expect(parseHost('localhost')!.hasPort, isFalse);
    expect(parseHost('[::1]:8081')!.host, '::1');
    expect(parseHost('https://example.com')!.port, 443);
    for (final bad in ['', 'not a host', 'ftp://example.com', 'a:b:c']) {
      expect(parseHost(bad), isNull, reason: bad);
    }
  });

  test('makeChannel picks the port and only uses TLS for https', () {
    for (final (host, port, secure) in [
      ('localhost', defaultPort, false),
      ('localhost:9000', 9000, false),
      ('https://example.com', 443, true),
      ('https://example.com:9000', 9000, true),
    ]) {
      final channel = makeChannel(host);
      expect(channel.port, port, reason: host);
      expect(channel.options.credentials.isSecure, secure, reason: host);
    }
    expect(() => makeChannel('not a host'), throwsFormatException);
  });
}
