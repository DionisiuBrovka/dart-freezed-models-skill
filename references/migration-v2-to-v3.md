# Migrating Freezed 2.x → 3.x

Freezed 3.0 (released February 2025) introduced breaking changes that touch nearly every Freezed file in a typical codebase. This reference covers the full migration: what to change, why, and how to do it efficiently.

## TL;DR — the five mechanical changes

1. **Add `abstract` or `sealed`** to every `@freezed` / `@Freezed(...)` class.
   - Single `factory` constructor → `abstract`.
   - Multiple `factory` constructors (union) → `sealed`.
2. **Replace `.when` / `.map` / `.maybeWhen` / `.maybeMap` / `.whenOrNull` / `.mapOrNull`** with Dart `switch` expressions/statements. These methods no longer exist in Freezed 3.x.
3. **Rename short private redirects** (`_Loading`, `_Error`) to public names (`LoadingState`, `ErrorState`) — required so `switch` cases referencing these types compile from other files.
4. **Replace `@JsonKey(ignore: true)`** with `@JsonKey(includeFromJson: false, includeToJson: false)` (the underlying `json_annotation` change).
5. **Bump versions** in `pubspec.yaml`, run `dart run build_runner build --delete-conflicting-outputs`.

The rest of this doc walks through each change with examples and edge cases.

## 1. The `abstract` / `sealed` requirement

In v2, this compiled fine:

```dart
@freezed
class Person with _$Person {
  const factory Person({required String name}) = _Person;
  factory Person.fromJson(Map<String, Object?> json) => _$PersonFromJson(json);
}
```

In v3, the same code fails because `_$Person` is now an abstract mixin and the class needs a keyword that lets Dart treat it accordingly.

**Single-constructor classes** become `abstract`:

```diff
 @freezed
-class Person with _$Person {
+abstract class Person with _$Person {
   const factory Person({required String name}) = _Person;
   factory Person.fromJson(Map<String, Object?> json) => _$PersonFromJson(json);
 }
```

**Multi-constructor classes (unions)** become `sealed`:

```diff
 @freezed
-class Model with _$Model {
+sealed class Model with _$Model {
   factory Model.first(String a) = First;
   factory Model.second(int b, bool c) = Second;
 }
```

Why `sealed` for unions? Because `switch` exhaustiveness checking requires it. The same keyword that satisfies Freezed's structural requirement also unlocks the language-level pattern matching you'll want to use anyway.

**Why not always use `sealed`?** Because `sealed` forbids subclassing from outside the same library (file). `abstract` doesn't have that restriction — useful when you actually want users to extend your model.

## 2. Replacing `when` / `map` with `switch`

Freezed 3.x removes all of: `when`, `whenOrNull`, `maybeWhen`, `map`, `mapOrNull`, `maybeMap`. They've been deprecated since Dart 3 added pattern matching (Dart 3.0, May 2023); now they're gone.

### The straightforward substitution

```dart
// v2 — when (destructured callback)
final label = state.when(
  loading: () => 'Loading…',
  data: (value) => 'Got $value',
  error: (msg) => 'Failed: $msg',
);

// v3 — switch expression
final label = switch (state) {
  Loading() => 'Loading…',
  Data(:final value) => 'Got $value',
  Error(:final msg) => 'Failed: $msg',
};
```

```dart
// v2 — map (callback receives the variant instance)
final label = state.map(
  loading: (loading) => 'Loading…',
  data: (data) => 'Got ${data.value}',
  error: (error) => 'Failed: ${error.msg}',
);

// v3 — same switch expression — pattern matching does both jobs
final label = switch (state) {
  Loading() => 'Loading…',
  Data(:final value) => 'Got $value',
  Error(:final msg) => 'Failed: $msg',
};
```

### `maybeWhen` / `maybeMap` (with `orElse`)

```dart
// v2
final value = state.maybeWhen(
  data: (v) => v,
  orElse: () => 0,
);

// v3 — use a wildcard pattern
final value = switch (state) {
  Data(:final value) => value,
  _ => 0,
};
```

### `whenOrNull` / `mapOrNull`

```dart
// v2
state.whenOrNull(error: (msg) => log(msg));

// v3 — if-case statement
if (state case Error(:final msg)) {
  log(msg);
}

// or, if you want a value:
final maybeMsg = switch (state) {
  Error(:final msg) => msg,
  _ => null,
};
```

For more pattern-matching idioms, see `pattern-matching.md`.

## 3. Renaming private redirects

In v2, it was idiomatic to write:

```dart
@freezed
class HomeState with _$HomeState {
  const factory HomeState.loading() = _Loading;
  const factory HomeState.loaded(List<Item> items) = _Loaded;
  const factory HomeState.error(String message) = _Error;
}
```

These `_Loading` / `_Loaded` / `_Error` types are private to the file. In v2 you never typed them in consumer code — `state.when(loading: ..., loaded: ..., error: ...)` was enough. In v3, with `switch`, you reference them by name: `case _Loading()` would fail to compile in another file.

The convention now is **public, fully-qualified names**:

```dart
@freezed
sealed class HomeState with _$HomeState {
  const factory HomeState.loading() = HomeLoadingState;
  const factory HomeState.loaded(List<Item> items) = HomeLoadedState;
  const factory HomeState.error(String message) = HomeErrorState;
}
```

The naming pattern "{base}{variant}{kind}" (e.g. `HomeLoadingState`, `HomeLoadedState`) is widely used with BLoC. For non-state unions, just pick clear names: `Result.data` → `ResultData`, `Result.error` → `ResultError`.

If you're migrating dozens of files, the rename can be done with a script — see "Bulk migration" below.

## 4. JsonKey — `ignore: true` deprecation

`json_serializable` deprecated `JsonKey(ignore: true)` in favor of the more granular pair `includeFromJson` / `includeToJson`. Freezed picks this up:

```diff
 @freezed
 abstract class User with _$User {
   const factory User({
     required String name,
-    @JsonKey(ignore: true) String? cachedHash,
+    @JsonKey(includeFromJson: false, includeToJson: false) String? cachedHash,
   }) = _User;

   factory User.fromJson(Map<String, Object?> json) => _$UserFromJson(json);
 }
```

`ignore: true` may still work on older `json_annotation` versions, but new code should use the explicit form.

## 5. Version bumps

In `pubspec.yaml`:

```yaml
dependencies:
  freezed_annotation: ^3.0.0  # was ^2.x.x

dev_dependencies:
  freezed: ^3.0.0  # was ^2.x.x
  json_serializable: ^6.8.0  # if used; older versions don't know about includeFromJson
```

Then:

```bash
flutter pub get   # or `dart pub get`
dart run build_runner build --delete-conflicting-outputs
```

The `--delete-conflicting-outputs` (or `-d`) flag is important because v3 generates a different layout; old `.freezed.dart` files will conflict.

## Edge cases worth knowing about

### Generic unions

If you had `@Freezed(genericArgumentFactories: true)` in v2, keep it — works the same. The class still needs `sealed`:

```dart
@Freezed(genericArgumentFactories: true)
sealed class ApiResponse<T> with _$ApiResponse<T> {
  const factory ApiResponse.data(T data) = ApiResponseData;
  const factory ApiResponse.error(String message) = ApiResponseError;

  factory ApiResponse.fromJson(
    Map<String, Object?> json,
    T Function(Object?) fromJsonT,
  ) =>
      _$ApiResponseFromJson(json, fromJsonT);
}
```

### Classes with `_()` and methods

In v2, if you added a private empty constructor for methods:

```dart
@freezed
class User with _$User {
  const User._();
  const factory User({required String name}) = _User;
  String shouted() => name.toUpperCase();
}
```

In v3, just add `abstract` — the `._()` constructor stays:

```dart
@freezed
abstract class User with _$User {
  const User._();
  const factory User({required String name}) = _User;
  String shouted() => name.toUpperCase();
}
```

### Classes that were deliberately mutable

If you had `@unfreezed` in v2, add `abstract`:

```diff
 @unfreezed
-class FormDraft with _$FormDraft {
+abstract class FormDraft with _$FormDraft {
   factory FormDraft({required String name}) = _FormDraft;
 }
```

### Code that used both `factory` and a regular constructor (rare)

v3's "mixed mode" formalizes this. If your v2 code did weird things to work around v2's lack of `extends` support, consider whether mixed mode now solves it more cleanly:

```dart
class Base {
  Base(this.id);
  final String id;
}

@freezed
class Doc extends Base with _$Doc {
  Doc({required String id, required this.title}) : super(id);

  @override
  final String title;

  factory Doc.fromJson(Map<String, Object?> json) => _$DocFromJson(json);
  Map<String, Object?> toJson() => _$DocToJson(this);
}
```

Notice this is `class`, not `abstract class` — mixed mode classes (no `factory` constructor) don't need the keyword.

## Bulk migration with a Dart script

For codebases with dozens or hundreds of Freezed files, a script does most of the mechanical work. The approach (credit: Zhetesoft's blog post) is to walk every `.dart` file in `lib/`, skip generated files (`.freezed.dart`, `.g.dart`), and rewrite line by line:

- Find `@freezed` annotation → next class line gets `abstract` or `sealed` prepended.
- Find factory redirects like `= _Loading;` → rewrite to a public name based on the parent class.

A pragmatic skeleton (save as `tool/migrate_freezed.dart`, run with `dart run tool/migrate_freezed.dart`):

```dart
import 'dart:io';
import 'dart:collection';

void main() async {
  final dartFiles = _listDartFiles();
  final handlers = UnmodifiableListView<MigrationHandler>([
    MigrationBlocFreezedHandler(),
    MigrationModelFreezedHandler(),
  ]);

  fileLoop:
  for (final file in dartFiles) {
    for (final handler in handlers) {
      if (file.path.contains(handler.shouldContain)) {
        await handler.migrate(file);
        continue fileLoop;
      }
    }
  }
}

List<File> _listDartFiles() {
  final dir = Directory('lib');
  final regex = RegExp(r'(?<!\.freezed)(?<!\.g)\.dart$');
  return dir
      .listSync(recursive: true)
      .where((e) => regex.hasMatch(e.path))
      .cast<File>()
      .toList();
}

sealed class MigrationHandler {
  bool shouldChangeNextLine = false;
  String get shouldContain;

  Future<void> migrate(File file) async {
    shouldChangeNextLine = false;
    await migrationLogic(file);
  }

  Future<void> migrationLogic(File file);

  bool isFreezedAnnotation(String line) {
    final hit = line.contains('@freezed') || line.contains('@Freezed(');
    shouldChangeNextLine = hit;
    return hit;
  }
}

/// For files that are unions (e.g. `_state.dart` / `_event.dart` / `_bloc.dart`)
/// where we want `sealed` and renamed redirects.
class MigrationBlocFreezedHandler extends MigrationHandler {
  @override
  String get shouldContain => '_state.dart'; // adapt to your project conventions

  @override
  Future<void> migrationLogic(File file) async {
    final lines = file.readAsLinesSync();
    file.writeAsStringSync('', mode: FileMode.write);
    String className = '';

    for (final line in lines) {
      if (shouldChangeNextLine && line.contains('class ')) {
        if (line.contains('sealed') || line.contains('abstract')) {
          className = _extractClassName(line);
          file.writeAsStringSync('$line\n', mode: FileMode.append);
        } else {
          className = _extractClassName(line);
          file.writeAsStringSync('sealed $line\n', mode: FileMode.append);
        }
        shouldChangeNextLine = false;
        continue;
      }
      if (isFreezedAnnotation(line)) {
        file.writeAsStringSync('$line\n', mode: FileMode.append);
        continue;
      }
      if (_isUnderscoreRedirect(line)) {
        file.writeAsStringSync('${_renameRedirect(line, className)}\n',
            mode: FileMode.append);
        continue;
      }
      file.writeAsStringSync('$line\n', mode: FileMode.append);
    }
  }

  String _extractClassName(String line) {
    final tokens = line.trim().split(RegExp(r'\s+'));
    final classIdx = tokens.indexOf('class');
    return classIdx >= 0 && classIdx + 1 < tokens.length
        ? tokens[classIdx + 1].split('<').first
        : '';
  }

  bool _isUnderscoreRedirect(String line) =>
      line.contains('factory') && RegExp(r'=\s*_[A-Z]\w*').hasMatch(line);

  String _renameRedirect(String line, String className) {
    return line.replaceAllMapped(RegExp(r'=\s*_(\w+)'), (m) {
      final variant = m.group(1)!;
      return '= $className$variant';
    });
  }
}

/// For ordinary single-constructor models, just adds `abstract`.
class MigrationModelFreezedHandler extends MigrationHandler {
  @override
  String get shouldContain => '.dart';

  @override
  Future<void> migrationLogic(File file) async {
    final lines = file.readAsLinesSync();
    file.writeAsStringSync('', mode: FileMode.write);

    for (final line in lines) {
      if (shouldChangeNextLine && line.contains('class ')) {
        if (line.contains('abstract') || line.contains('sealed')) {
          file.writeAsStringSync('$line\n', mode: FileMode.append);
        } else {
          file.writeAsStringSync('abstract $line\n', mode: FileMode.append);
        }
        shouldChangeNextLine = false;
        continue;
      }
      if (isFreezedAnnotation(line)) {
        file.writeAsStringSync('$line\n', mode: FileMode.append);
      } else {
        file.writeAsStringSync('$line\n', mode: FileMode.append);
      }
    }
  }
}
```

What this does NOT cover (do these by hand or with IDE refactor):

- Removing all `.when` / `.map` calls — these are too contextual to safely auto-rewrite.
- Renaming references to the old `_Loading` types in consumer code — Dart's IDE rename refactor handles this once the declaration is updated.
- `@JsonKey(ignore: true)` → `includeFromJson: false, includeToJson: false` — easy global find/replace.

Recommended workflow:

1. Run the script.
2. Run `dart run build_runner build -d`. Most "missing class member" errors disappear here.
3. Compile errors that remain are almost entirely `.when` / `.map` call sites — fix them with the patterns from `pattern-matching.md`.
4. Run tests.

## When NOT to migrate

Some pinned dependencies still require `freezed_annotation: ^2.x.x` (e.g. older `flutter_stripe`). If you hit a dep conflict, your options are:

- Wait for the package maintainer to bump (or PR it).
- Stay on Freezed 2.x for now — it's still functional.
- Override the constraint with `dependency_overrides:` in `pubspec.yaml` if you've verified the upstream package doesn't actually use any 2.x-only Freezed APIs.

Don't blindly override; some packages do generate code against `freezed_annotation` v2 internals.
