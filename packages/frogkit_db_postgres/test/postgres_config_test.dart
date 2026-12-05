import 'package:frogkit_db_postgres/src/postgres_config.dart';
import 'package:postgres/postgres.dart' as pg;
import 'package:test/test.dart';

void main() {
  test('defaults and percent-decoding', () {
    final c =
        PostgresConfig.parse('postgres://us%40er:p%3Ass@db.example:6543/app');
    expect(c.host, 'db.example');
    expect(c.port, 6543);
    expect(c.database, 'app');
    expect(c.user, 'us@er');
    expect(c.password, 'p:ss');
    expect(c.sslMode, pg.SslMode.require);
    expect(c.maxConnections, 5);
    expect(c.applicationName, 'frogkit');
    expect(c.toEndpoint().password, 'p:ss');
    final s = c.toSettings();
    expect(s.timeZone, 'UTC');
    expect(s.applicationName, 'frogkit');
    expect(s.sslMode, pg.SslMode.require);
    expect(c.toString(), isNot(contains('p:ss')));
  });

  test('port default, sslMode values, optional credentials', () {
    final a = PostgresConfig.parse(
      'postgresql://host/db?sslMode=disable',
      maxConnections: 2,
      applicationName: 'x',
    );
    expect(a.port, 5432);
    expect(a.user, isNull);
    expect(a.password, isNull);
    expect(a.sslMode, pg.SslMode.disable);
    expect(a.maxConnections, 2);
    expect(a.applicationName, 'x');
    expect(
      PostgresConfig.parse('postgres://u@h/d?sslMode=verifyFull').sslMode,
      pg.SslMode.verifyFull,
    );
    expect(PostgresConfig.parse('postgres://u@h/d').password, isNull);
  });

  test('invalid URLs throw ArgumentError without leaking the password', () {
    const bad = [
      'http://u:hunter2@h/d',
      'postgres://u:hunter2@/d',
      'postgres://u:hunter2@h',
      'postgres://u:hunter2@h/d?sslMode=bogus',
      'postgres://u:hunter2@h:notaport/d',
    ];
    for (final url in bad) {
      expect(
        () => PostgresConfig.parse(url),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.toString(),
            'message',
            isNot(contains('hunter2')),
          ),
        ),
        reason: url,
      );
    }
    expect(
      () => PostgresConfig.parse('postgres://h/d', maxConnections: 0),
      throwsArgumentError,
    );
  });

  test('malformed percent-encoding does not leak the password', () {
    expect(
      () => PostgresConfig.parse('postgres://u:s3cret%ff@h/d'),
      throwsA(
        isA<ArgumentError>().having(
          (e) => e.toString(),
          'message',
          allOf(isNot(contains('s3cret')), isNot(contains('%ff'))),
        ),
      ),
    );
  });
}
