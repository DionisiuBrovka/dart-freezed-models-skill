// Generic Freezed union — the canonical "Result<T>" / "ApiResponse<T>" pattern.
//
// `genericArgumentFactories: true` is what enables fromJson/toJson with a
// generic type parameter — Dart erases generics at runtime, so the deserializer
// needs an explicit callback to construct `T`.
//
// Usage:
//   final json = jsonDecode(rawString) as Map<String, Object?>;
//   final response = ApiResponse<User>.fromJson(
//     json,
//     (data) => User.fromJson(data! as Map<String, Object?>),
//   );

import 'package:freezed_annotation/freezed_annotation.dart';

part 'api_response.freezed.dart';
part 'api_response.g.dart';

@Freezed(genericArgumentFactories: true)
sealed class ApiResponse<T> with _$ApiResponse<T> {
  const factory ApiResponse.data(T data) = ApiResponseData;
  const factory ApiResponse.error({
    required String message,
    int? statusCode,
  }) = ApiResponseError;
  const factory ApiResponse.loading() = ApiResponseLoading;

  factory ApiResponse.fromJson(
    Map<String, Object?> json,
    T Function(Object?) fromJsonT,
  ) =>
      _$ApiResponseFromJson(json, fromJsonT);
}

// Consumer example:
//
// void handle(ApiResponse<User> response) {
//   final widget = switch (response) {
//     ApiResponseData(:final data) => UserCard(user: data),
//     ApiResponseLoading() => const CircularProgressIndicator(),
//     ApiResponseError(:final message, :final statusCode) =>
//         ErrorView(message: message, code: statusCode),
//   };
// }
//
// To set genericArgumentFactories project-wide, add to build.yaml:
//
// targets:
//   $default:
//     builders:
//       freezed:
//         options:
//           generic_argument_factories: true
