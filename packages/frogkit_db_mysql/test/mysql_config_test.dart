import 'package:frogkit_db_mysql/src/mysql_config.dart';
import 'package:test/test.dart';

void main() {
  test('defaults, schemes and percent-decoding', () {
    final c = MysqlConfig.parse('mysql://u%40x:p%3Aw@db.local/app');
    expect(c.host, 'db.local');
    expect(c.port, 3306);
    expect(c.database, 'app');
    expect(c.user, 'u@x');
    expect(c.password, 'p:w');
    expect(c.sslMode, MysqlSslMode.require);
    expect(c.secure, isTrue);
    expect(c.verifyServerCertificate, isFalse);
    expect(c.allowPublicKeyRetrieval, isFalse);
    expect(c.maxConnections, 5);
    expect(c.toString(), isNot(contains('p:w')));
    final m = MysqlConfig.parse('mariadb://u@h:3307/d', maxConnections: 2);
    expect(m.port, 3307);
    expect(m.password, '');
    expect(m.maxConnections, 2);
  });

  test('sslMode values', () {
    final off = MysqlConfig.parse('mysql://u:p@h/d?sslMode=disable');
    expect(off.secure, isFalse);
    expect(off.allowPublicKeyRetrieval, isTrue);
    final full = MysqlConfig.parse('mysql://u:p@h/d?sslMode=verifyFull');
    expect(full.secure, isTrue);
    expect(full.verifyServerCertificate, isTrue);
    expect(full.allowPublicKeyRetrieval, isFalse);
  });

  test('invalid URLs throw ArgumentError that hides the password', () {
    const pw = 'hunter2';
    final bad = [
      'postgres://u:$pw@h/d',
      'mysql://u:$pw@/d',
      'mysql://u:$pw@h',
      'mysql://u:$pw@h/d?sslMode=bogus',
      'mysql://h/d',
      'mysql://u:$pw%E0%A4%A@h/d',
      'mysql://u:$pw@h:99999999/d',
      'mysql://u:$pw@h:abc/d',
    ];
    for (final url in bad) {
      expect(
        () => MysqlConfig.parse(url),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.toString(),
            'message',
            isNot(contains(pw)),
          ),
        ),
        reason: url,
      );
    }
    expect(
      () => MysqlConfig.parse('mysql://u:p@h/d', maxConnections: 0),
      throwsArgumentError,
    );
  });
}
