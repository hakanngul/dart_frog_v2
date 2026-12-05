/// TLS mode of a MySQL or MariaDB connection.
enum MysqlSslMode {
  /// Plain TCP. The only mode that allows public key retrieval.
  disable,

  /// TLS without certificate verification (default).
  require,

  /// TLS with certificate verification.
  verifyFull,
}

String _decode(String value) {
  try {
    return Uri.decodeComponent(value);
  } on Object {
    // The driver's message would echo the component, so it is not reused.
    throw ArgumentError(
      'Invalid MySQL URL: user or password is not valid percent-encoding',
    );
  }
}

/// Connection configuration parsed from a `mysql://` or `mariadb://` URL.
final class MysqlConfig {
  MysqlConfig._({
    required this.host,
    required this.port,
    required this.database,
    required this.user,
    required this.password,
    required this.sslMode,
    required this.maxConnections,
  });

  /// Parses `mysql://user:pass@host:port/db?sslMode=require`.
  ///
  /// `sslMode` is `disable`, `require` (default) or `verifyFull`. User and
  /// password are percent-decoded. Throws [ArgumentError] for an invalid URL;
  /// its message never contains the URL or the password.
  factory MysqlConfig.parse(String url, {int maxConnections = 5}) {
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
      throw ArgumentError('Invalid MySQL URL');
    }
    if ((uri.scheme != 'mysql' && uri.scheme != 'mariadb') ||
        uri.host.isEmpty) {
      throw ArgumentError(
        'Invalid MySQL URL: expected mysql://user:pass@host:port/db',
      );
    }
    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) {
      throw ArgumentError('Invalid MySQL URL: port is out of range');
    }
    final database = uri.pathSegments.isEmpty ? '' : uri.pathSegments.first;
    if (database.isEmpty) {
      throw ArgumentError('Invalid MySQL URL: database name is missing');
    }
    final sslMode = switch (uri.queryParameters['sslMode']) {
      null || 'require' => MysqlSslMode.require,
      'disable' => MysqlSslMode.disable,
      'verifyFull' => MysqlSslMode.verifyFull,
      _ => throw ArgumentError(
          'Invalid MySQL URL: sslMode must be '
          'disable, require or verifyFull',
        ),
    };

    final info = uri.userInfo;
    final colon = info.indexOf(':');
    final user = _decode(colon < 0 ? info : info.substring(0, colon));
    if (user.isEmpty) {
      throw ArgumentError('Invalid MySQL URL: user is missing');
    }
    final password = colon < 0 ? '' : _decode(info.substring(colon + 1));

    return MysqlConfig._(
      host: uri.host,
      port: uri.hasPort ? uri.port : 3306,
      database: database,
      user: user,
      password: password,
      sslMode: sslMode,
      maxConnections: maxConnections,
    );
  }

  /// Server host.
  final String host;

  /// Server port (default 3306).
  final int port;

  /// Database name.
  final String database;

  /// User name.
  final String user;

  /// Password, percent-decoded; empty when the URL has none.
  final String password;

  /// TLS mode (default [MysqlSslMode.require]).
  final MysqlSslMode sslMode;

  /// Maximum pool size; used by the pool only.
  final int maxConnections;

  /// Whether the driver uses TLS.
  bool get secure => sslMode != MysqlSslMode.disable;

  /// Whether the driver verifies the server certificate.
  bool get verifyServerCertificate => sslMode == MysqlSslMode.verifyFull;

  /// Public key retrieval is only allowed on plain TCP; with TLS the
  /// password is protected by the channel and no retrieval is needed.
  bool get allowPublicKeyRetrieval => sslMode == MysqlSslMode.disable;

  @override
  String toString() => 'MysqlConfig($host:$port/$database)';
}
