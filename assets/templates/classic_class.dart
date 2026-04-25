// Mixed mode — when you need:
//   - to extend another class (`extends Base`)
//   - non-const default values (DateTime.now(), Uuid.v4(), etc.)
//   - complex constructor logic that doesn't fit @Default / @Assert
//
// Freezed still generates: ==, hashCode, toString, copyWith.
// You write: the constructor, the final fields, fromJson/toJson if needed.
//
// Notes:
//   - Use `class` (NOT `abstract class`) for mixed mode with no factory.
//   - All Freezed-generated fields must be marked `@override` because the
//     mixin declares them abstract.
//   - For JSON, add @JsonSerializable() and write toJson manually.

import 'package:freezed_annotation/freezed_annotation.dart';

part 'event.freezed.dart';
part 'event.g.dart';

class BaseEvent {
  const BaseEvent({required this.source});
  final String source;
}

@freezed
@JsonSerializable()
class TimedEvent extends BaseEvent with _$TimedEvent {
  TimedEvent({
    required this.name,
    required super.source,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  @override
  final String name;

  @override
  final DateTime createdAt;

  factory TimedEvent.fromJson(Map<String, Object?> json) =>
      _$TimedEventFromJson(json);

  Map<String, Object?> toJson() => _$TimedEventToJson(this);
}

// Mixed mode also works for sealed unions when one variant needs `extends`:
//
// @freezed
// sealed class Result<T> with _$Result<T> {
//   const Result._();
//   const factory Result.data(T value) = ResultData;
//   const factory Result.error(Object error) = ResultError;
// }
//
// @freezed
// abstract class ResultData<T> extends Result<T> with _$ResultData<T> {
//   const factory ResultData(T value) = _ResultData;
//   const ResultData._() : super._();
// }
