abstract final class ApiConstants {
  static const String baseUrl = String.fromEnvironment('API_BASE_URL');
  static const String apiKey = String.fromEnvironment('X_API_KEY');
  static const String apiKeyHeader = 'X-Api-Key';

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration sendTimeout = Duration(seconds: 30);
  static const Duration logoutTimeout = Duration(seconds: 5);

  static const int defaultPageSize = 10;
  static const int unauthorizedStatus = 401;
  static const int conflictStatus = 409;
  static const int validationStatus = 422;
}
