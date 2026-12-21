enum PveErrorType {
  network,
  tlsCertificate,
  unauthorized,
  tfaRequired,
  forbidden,
  notFound,
  serverError,
  invalidResponse,
  unknown,
}

class PveApiException implements Exception {
  final PveErrorType type;
  final String message;
  final int? statusCode;
  final String? tfaChallenge;
  final Object? cause;

  const PveApiException({
    required this.type,
    required this.message,
    this.statusCode,
    this.tfaChallenge,
    this.cause,
  });

  bool get requiresTotp => type == PveErrorType.tfaRequired;

  @override
  String toString() =>
      'PveApiException(type: $type, statusCode: $statusCode, message: $message)';
}
