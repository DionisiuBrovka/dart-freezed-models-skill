# dart-freezed-models-skill

A Claude Code skill for writing, refactoring, and debugging Dart/Flutter data models built with the [Freezed](https://pub.dev/packages/freezed) package. Targets **Freezed 3.x** (released February 2025), with full coverage of migration from 2.x.

## What this skill does

When invoked, this skill guides Claude to:

- Generate correct Freezed models for any use case (immutable data classes, mutable drafts, unions, generics, mixed-mode)
- Refactor plain Dart classes or Freezed 2.x code to Freezed 3.x idioms
- Debug build_runner errors, JSON serialization issues, and pattern matching problems
- Apply the right shape for the job — single class vs. sealed union vs. mixed mode — without over-engineering

## Trigger conditions

The skill activates on any of:

- "freezed", "@freezed", "@unfreezed", `_$ClassName` mixin, `.freezed.dart` part files
- `freezed_annotation`, `freezed_lint`, `genericArgumentFactories`, `@Default`, `@FreezedUnionValue`
- Deep `copyWith`, pattern matching on Freezed unions
- Russian phrasing: "freezed модель", "сделай модель на freezed", "мигрируй на freezed 3"
- User pastes Freezed code for review, asks about JSON for a Freezed class
- Errors like "missing mixin", "must be abstract or sealed"

Does **not** trigger for non-Dart projects or plain `json_serializable` without Freezed.

## Repository structure

```
assets/templates/          Ready-to-copy starter templates
  single_model.dart        @freezed abstract class with JSON
  union_state.dart         @freezed sealed class for BLoC/Cubit state
  generic_response.dart    Generic Result<T> / ApiResponse<T>
  classic_class.dart       Mixed-mode with extends + non-const defaults

references/                Deep-dive reference documents
  migration-v2-to-v3.md   Full v2 → v3 migration: checklist + Dart migration script
  json-serialization.md    json_serializable integration: unions, generics, converters
  pattern-matching.md      Dart 3 switch patterns replacing .when/.map
  troubleshooting.md       Error-to-fix table: build, JSON, copyWith, IDE issues

SKILL.md                   Skill definition (loaded by Claude Code)
```

## The five model shapes

| Use case | Shape | Dart keyword |
|---|---|---|
| Immutable data class (User, Product, Settings) | Single class | `@freezed abstract class` |
| Mutable draft (form state, editable buffer) | Single mutable class | `@unfreezed abstract class` |
| State machine / sum type (BlocState, Result, ApiResponse) | Union | `@freezed sealed class` |
| Needs `extends` or non-const defaults | Mixed mode | `@freezed class` |
| One union variant with custom methods | Ejected variant | Manual subclass |

## Key Freezed 3.x changes from 2.x

1. Every `@freezed` class must be `abstract` (single ctor) or `sealed` (union)
2. `.when` / `.map` / `.maybeWhen` / `.maybeMap` **are removed** — use Dart `switch`
3. Union variant names must be **public** (e.g. `HomeLoadingState`, not `_Loading`) for pattern matching to work across files
4. `@JsonKey(ignore: true)` is deprecated — use `@JsonKey(includeFromJson: false, includeToJson: false)`

## Quick setup

```bash
# Flutter
flutter pub add freezed_annotation
flutter pub add dev:build_runner dev:freezed

# JSON support (optional)
flutter pub add json_annotation
flutter pub add dev:json_serializable

# Lint support (optional but recommended)
dart pub add dev:custom_lint dev:freezed_lint
```

Then generate:

```bash
dart run build_runner build -d
# or watch mode:
dart run build_runner watch -d
```

## Example: immutable data class

```dart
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
  }) = _User;

  factory User.fromJson(Map<String, Object?> json) => _$UserFromJson(json);
}
```

## Example: sealed union for state

```dart
@freezed
sealed class HomeState with _$HomeState {
  const factory HomeState.initial() = HomeInitialState;
  const factory HomeState.loading() = HomeLoadingState;
  const factory HomeState.loaded({required List<String> items}) = HomeLoadedState;
  const factory HomeState.error({required String message}) = HomeErrorState;
}

// Consumed with switch (exhaustiveness checked at compile time):
Widget build(BuildContext context) {
  return switch (state) {
    HomeInitialState() => const SizedBox.shrink(),
    HomeLoadingState() => const CircularProgressIndicator(),
    HomeLoadedState(:final items) => ListView(/* ... */),
    HomeErrorState(:final message) => Text(message),
  };
}
```

## References

- [Freezed on pub.dev](https://pub.dev/packages/freezed)
- [freezed_annotation](https://pub.dev/packages/freezed_annotation)
- [freezed_lint](https://pub.dev/packages/freezed_lint)
- [json_serializable](https://pub.dev/packages/json_serializable)
