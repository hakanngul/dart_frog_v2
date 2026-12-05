import 'package:postgres/postgres.dart' as pg;

String _decode(String value) {
  try {
    return Uri.decodeComponent(value);
  } on Object {
    // The driver's message would echo the component, so it is not reused.
    throw ArgumentError(
      'Invalid PostgreSQL URL: user or password is not valid percent-encoding',
    );
  }
}

/// Connection configuration parsed from a `postgres://` URL.
final class PostgresConfig {
  PostgresConfig._({
    required this.host,
    required this.port,
    required this.database,
    required this.user,
    required this.password,
    required this.sslMode,
    required this.maxConnections,
    required this.applicationName,
  });

  /// Parses `postgres://user:pass@host:port/db?sslMode=require`.
  ///
  /// `sslMode` is `disable`, `require` (default) or `verifyFull`. User and
  /// password are percent-decoded. Throws [ArgumentError] for an invalid URL;
  /// its message never contains the URL or the password.
  factory PostgresConfig.parse(
    String url, {
    int maxConnections = 5,
    String applicationName = 'frogkit',
  }) {
    if (maxConnections < 1) {
      throw ArgumentError.value(
        maxConnections,
        'maxConnections',
        'must be at least 1',
      );
    }
    final Uri uri;
    try {
      uri = Uri.parse(url);
    } on FormatException {
      throw ArgumentError('Invalid PostgreSQL URL');
    }
    if ((uri.scheme != 'postgres' && uri.scheme != 'postgresql') ||
        uri.host.isEmpty) {
      throw ArgumentError(
        'Invalid PostgreSQL URL: expected postgres://user:pass@host:port/db',
      );
    }
    final database = uri.pathSegments.isEmpty ? '' : uri.pathSegments.first;
    if (database.isEmpty) {
      throw ArgumentError('Invalid PostgreSQL URL: database name is missing');
    }
    final sslMode = switch (uri.queryParameters['sslMode']) {
      null || 'require' => pg.SslMode.require,
      'disable' => pg.SslMode.disable,
      'verifyFull' => pg.SslMode.verifyFull,
      _ => throw ArgumentError(
          'Invalid PostgreSQL URL: sslMode must be '
          'disable, require or verifyFull',
        ),
    };

    String? user;
    String? password;
    final info = uri.userInfo;
    if (info.isNotEmpty) {
      final colon = info.indexOf(':');
      user = _decode(colon < 0 ? info : info.substring(0, colon));
      if (colon >= 0) password = _decode(info.substring(colon + 1));
    }

    return PostgresConfig._(
      host: uri.host,
      port: uri.hasPort ? uri.port : 5432,
      database: database,
      user: user,
      password: password,
      sslMode: sslMode,
      maxConnections: maxConnections,
      applicationName: applicationName,
    );
  }

  /// Server host.
  final String host;

  /// Server port (default 5432).
  final int port;

  /// Database name.
  final String database;

  /// User name, if given.
  final String? user;

  /// Password, percent-decoded, if given.
  final String? password;

  /// TLS mode (default [pg.SslMode.require]).
  final pg.SslMode sslMode;

  /// Maximum pool size; used by the pool only.
  final int maxConnections;

  /// Value of `application_name` for every session.
  final String applicationName;

  /// The driver endpoint.
  pg.Endpoint toEndpoint() => pg.Endpoint(
        host: host,
        port: port,
        database: database,
        username: user,
        password: password,
      );

  /// Session settings: UTC time zone, application name and TLS mode.
  pg.ConnectionSettings toSettings() => pg.ConnectionSettings(
        applicationName: applicationName,
        timeZone: 'UTC',
        sslMode: sslMode,
      );

  @override
  String toString() => 'PostgresConfig($host:$port/$database)';
}
