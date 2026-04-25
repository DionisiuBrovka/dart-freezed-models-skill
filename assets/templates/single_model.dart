// Single immutable Freezed data class with JSON serialization.
//
// Usage:
//   1. Copy this file into your project (rename `User` and the file).
//   2. Replace fields with your domain.
//   3. Run: dart run build_runner build -d
//
// What you get for free:
//   - const constructor
//   - operator ==, hashCode (value-based)
//   - toString (lists all fields)
//   - copyWith with null support
//   - fromJson / toJson via json_serializable

import 'package:freezed_annotation/freezed_annotation.dart';

part 'user.freezed.dart';
part 'user.g.dart';

@freezed
abstract class User with _$User {
  const factory User({
    required String id,
    required String name,
    @Default(0) int age,
    String? email,
    @JsonKey(name: 'created_at') DateTime? createdAt,
  }) = _User;

  factory User.fromJson(Map<String, Object?> json) => _$UserFromJson(json);
}

// To add methods/getters, declare the private empty constructor:
//
// @freezed
// abstract class User with _$User {
//   const User._();
//
//   const factory User({
//     required String firstName,
//     required String lastName,
//   }) = _User;
//
//   factory User.fromJson(Map<String, Object?> json) => _$UserFromJson(json);
//
//   String get fullName => '$firstName $lastName';
// }
