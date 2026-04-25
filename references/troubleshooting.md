# Freezed troubleshooting

A reference for the errors users actually hit when using Freezed, especially during the v2 → v3 transition. Walk top-to-bottom: most common issues first.

## Build / generation issues

### "Class must be marked as 'abstract', 'sealed', or implement _$Foo" (or similar)

You're on Freezed 3.x with v2-style code. Add the keyword:

```diff
 @freezed
-class Person with _$Person {
+abstract class Person with _$Person {
```

If the class has multiple `factory` constructors, use `sealed` instead. See `migration-v2-to-v3.md`.

### "The non-abstract class _$_Foo is missing implementations for these members"

You added a method or getter to your Freezed class without the private empty constructor. Fix:

```dart
@freezed
abstract class User with _$User {
  const User._(); // <-- add this

  const factory User({required String name}) = _User;

  String shouted() => name.toUpperCase();
}
```

The `freezed_lint` rule `freezed_missing_private_empty_constructor` catches this automatically.

### "Could not find a generator for `_$Foo`" or "Undefined name `_Foo`"

`build_runner` hasn't run, or a previous run failed. Run:

```bash
dart run build_runner build --delete-conflicting-outputs
```

If errors persist, try a clean rebuild:

```bash
dart run build_runner clean
dart run build_runner build -d
```

`-d` is shorthand for `--delete-conflicting-outputs`.

### "Multiple builders apply" / outputs conflict

Old `.freezed.dart` or `.g.dart` files conflict with new ones. Force-delete:

```bash
dart run build_runner build --delete-conflicting-outputs
```

If that doesn't help, delete generated files manually:

```bash
find . -name "*.freezed.dart" -delete
find . -name "*.g.dart" -delete
dart run build_runner build
```

### `build_runner` hangs forever / consumes huge memory

Common in large monorepos. Try:

1. `dart run build_runner clean` then rebuild.
2. Add `--release` mode: `dart run build_runner build --release` (sometimes finishes when debug doesn't).
3. Check for circular `part` directives or recursive imports.
4. Restart your IDE — it can hold file locks that confuse the builder.

### "freezed_missing_mixin" lint warning

You forgot the `with _$ClassName` mixin or the `part 'foo.freezed.dart';` directive. Without these, Freezed silently doesn't generate anything.

```dart
// Wrong — Freezed won't run
@freezed
abstract class User {
  const factory User({required String name}) = _User;
}

// Right
@freezed
abstract class User with _$User {     // <-- mixin
  const factory User({required String name}) = _User;
}
```

And at the top of the file:

```dart
part 'user.freezed.dart';   // <-- required
part 'user.g.dart';         // <-- if using JSON
```

## JSON issues

### `fromJson` / `toJson` not being generated

Walk the checklist:

1. `part 'foo.g.dart';` directive present?
2. `json_serializable` in `dev_dependencies`?
3. Factory uses arrow syntax: `factory Foo.fromJson(...) => _$FooFromJson(...);` — Freezed only generates `toJson` if `fromJson` is `=>`, not block-bodied.
4. For classic / mixed-mode classes: `@JsonSerializable()` annotation present and `Map<String, Object?> toJson() => _$FooToJson(this);` declared?
5. `build_runner` actually run? Stale `.g.dart` doesn't auto-update.

### "Type ... can't be assigned to ... runtimeType" on a union fromJson

The JSON payload doesn't have the discriminator field Freezed expects. Default is `runtimeType`. Either:

- Make the API include `runtimeType: "..."` matching the constructor name, or
- Set a custom key: `@Freezed(unionKey: 'type', unionValueCase: FreezedUnionCase.pascal)`, or
- Use `@FreezedUnionValue('CustomName')` per variant, or
- Write a `JsonConverter` that infers the variant from the payload shape.

See `json-serialization.md` for the full pattern.

### Nested objects serialize as `"Instance of 'Foo'"`

Cause: `explicit_to_json` is off (the default). Fix per-class:

```dart
@JsonSerializable(explicitToJson: true)
const factory MyClass(...) = _MyClass;
```

Or globally in `build.yaml`:

```yaml
targets:
  $default:
    builders:
      json_serializable:
        options:
          explicit_to_json: true
```

### `@JsonKey(ignore: true)` is deprecated

Replace:

```diff
-@JsonKey(ignore: true) String? cachedHash,
+@JsonKey(includeFromJson: false, includeToJson: false) String? cachedHash,
```

The new form is more granular: you can ignore in only one direction. See `json-serialization.md`.

### Generic `fromJson` won't compile

For generic Freezed classes you need `genericArgumentFactories`:

```dart
@Freezed(genericArgumentFactories: true)
sealed class ApiResponse<T> with _$ApiResponse<T> {
  const factory ApiResponse.data(T data) = ApiResponseData;

  factory ApiResponse.fromJson(
    Map<String, Object?> json,
    T Function(Object?) fromJsonT,
  ) =>
      _$ApiResponseFromJson(json, fromJsonT);
}
```

Then call: `ApiResponse<User>.fromJson(json, (data) => User.fromJson(data! as Map<String, Object?>))`.

## Default value / constructor issues

### "@Default(DateTime.now()) won't compile"

`@Default` requires a const expression, and `DateTime.now()` is non-const. Two fixes:

**Option A — `._()` constructor with fallback:**

```dart
@freezed
abstract class Event with _$Event {
  Event._({DateTime? createdAt}) : createdAt = createdAt ?? DateTime.now();

  factory Event({required String name, DateTime? createdAt}) = _Event;

  @override
  final DateTime createdAt;
}
```

**Option B — classic class:**

```dart
@freezed
class Event with _$Event {
  Event({required this.name, DateTime? createdAt})
      : createdAt = createdAt ?? DateTime.now();

  @override
  final String name;
  @override
  final DateTime createdAt;
}
```

### Asserts don't work in factory constructors

Dart syntax doesn't allow asserts on a redirecting `factory`. Use `@Assert`:

```dart
@freezed
abstract class Person with _$Person {
  @Assert('name.isNotEmpty', 'name cannot be empty')
  const factory Person({required String name}) = _Person;
}
```

### Need to call `super(...)` from a Freezed class

Use mixed mode — drop `factory`, write a regular constructor:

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
}
```

Note `class` (not `abstract class`) — mixed-mode classes don't take the `abstract` keyword.

## copyWith issues

### `copyWith` doesn't accept `null` for a nullable field

If `name` is `String?`, `obj.copyWith(name: null)` should work — Freezed handles it. If it's not, check:

- Are you actually on Freezed 3.x? (Older versions had quirks.)
- Is the field's type actually nullable in the factory?
- Did you accidentally make it required-named without `?`?

### Deep copyWith returns null and code won't compile

You're chaining through a nullable nested model:

```dart
// Director's assistant might be null
company.copyWith.director.assistant(name: 'Bob'); // doesn't compile
```

Use the null-aware `?.call`:

```dart
company.copyWith.director.assistant?.call(name: 'Bob');
```

This returns `null` if `assistant` was null. Adjust the surrounding code to handle the optional result.

### `copyWith` returns the wrong subtype on a union

For sealed unions, `copyWith` returns the same variant — calling `state.copyWith(loading: true)` doesn't change variant. To switch variants, just construct the new variant directly:

```dart
return const HomeState.loading(); // not state.copyWith(...)
```

## Pattern matching issues (Freezed 3.x)

### "non-exhaustive switch"

Either add the missing case or add a wildcard `_ =>` (only do that if you genuinely don't care about new variants).

### `switch` case can't find variant type

Variant types must be importable. If you wrote `_Loading` (private), it's only accessible within the same file. Rename to a public name:

```diff
- const factory HomeState.loading() = _Loading;
+ const factory HomeState.loading() = HomeLoadingState;
```

### `case Loading:` is a syntax error

Type patterns need parentheses: `case Loading():`. The trailing `()` distinguishes the type pattern from a constant expression match.

## IDE issues

### IDE shows red squiggles even after `build_runner` succeeded

The Dart analyzer cached an old version. Try:

- VS Code: "Dart: Restart Analysis Server" command palette entry.
- IntelliJ / Android Studio: File → Invalidate Caches → Restart.

If that doesn't work, the generated file may genuinely be missing — check `.freezed.dart` exists.

### "Member not found" on a freshly-added constructor parameter

The mixin (`_$Foo`) is regenerated by `build_runner`, but your file was edited after the last build. Rerun build_runner. With `watch -d` mode, this is instantaneous.

## Lint configuration

Recommended lints for catching common mistakes:

```bash
dart pub add dev:custom_lint dev:freezed_lint
```

```yaml
# analysis_options.yaml
analyzer:
  plugins:
    - custom_lint
  errors:
    invalid_annotation_target: ignore  # for json_serializable + freezed combo
```

Then run `dart run custom_lint` to see the rules in action.

The two rules `freezed_lint` ships:

- `freezed_missing_mixin` — class is missing `with _$ClassName` or the `part` file.
- `freezed_missing_private_empty_constructor` — class has methods/getters but no `Class._()` constructor.

You may need to restart the IDE after installing for it to pick up the plugin.

## When all else fails

1. `dart run build_runner clean && dart pub get && dart run build_runner build -d`.
2. Delete `.dart_tool/` and try again.
3. Check the actual generated `.freezed.dart` / `.g.dart` — sometimes the error is upstream and the generator silently produced nothing.
4. Check `pubspec.lock` to confirm you're on the version you think you are. Mixing `freezed: ^3.0.0` with `freezed_annotation: ^2.x.x` (or vice versa) is a guaranteed mess.
