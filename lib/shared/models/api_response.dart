import 'package:field_orders/shared/models/page_meta.dart';

class ApiResponse<T> {
  const ApiResponse({
    required this.status,
    required this.message,
    required this.data,
    this.meta,
  });

  factory ApiResponse.fromMap(
    Map<String, dynamic> map,
    T Function(Object? data) parseData,
  ) => ApiResponse(
    status: map['status'] as int,
    message: map['message'] as String,
    data: parseData(map['data']),
    meta: map['meta'] == null
        ? null
        : PageMeta.fromMap(map['meta'] as Map<String, dynamic>),
  );

  final int status;
  final String message;
  final T data;
  final PageMeta? meta;

  Map<String, dynamic> toMap(Object? Function(T data) dataToMap) => {
    'status': status,
    'message': message,
    'data': dataToMap(data),
    if (meta != null) 'meta': meta!.toMap(),
  };

  @override
  String toString() =>
      'ApiResponse(status: $status, message: $message, data: $data, meta: $meta)';
}
