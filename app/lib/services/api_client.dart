/// What went wrong talking to the Confluo server or, through it, a
/// platform, in a form the UI can act on.
enum ApiErrorKind {
  network,
  timeout,
  unauthorized,
  rateLimited,
  paymentRequired,
  server,
  badResponse,
  notConfigured,
}

class ApiException implements Exception {
  ApiException(this.kind, this.message, {this.statusCode});

  final ApiErrorKind kind;
  final String message;
  final int? statusCode;

  bool get needsReconnect => kind == ApiErrorKind.unauthorized;

  @override
  String toString() => message;
}
