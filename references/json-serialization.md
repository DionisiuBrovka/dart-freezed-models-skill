# JSON serialization with Freezed

Freezed itself doesn't generate `fromJson` / `toJson` — it integrates with `json_serializable`. This reference covers the full integration: simple cases, unions, generics, custom converters, and the common pitfalls.

## Setup

```bash
flutter pub add json_annotation
flutter pub add dev:json_serializable
```

In `analysis_options.yaml`:

```yaml
analyzer:
  errors:
    invalid_annotation_target: ignore
```

(Recent `json_serializable` + `meta` versions emit this warning on Freezed-generated annotations; ignoring it is the standard fix.)

## The basic recipe

Three things must be present for Freezed to wire `json_serializable`:

1. `part 'foo.g.dart';` directive.
2. A `factory Foo.fromJson(...) => _$FooFromJson(...);` factory **using arrow syntax** (Freezed only generates the `toJson` if `fromJson` is `=>`).
3. The class is `@freezed` (or `@Freezed(...)`).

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

`toJson` is added by Freezed automatically — no explicit declaration needed for `@freezed` classes (the mixin contributes it).

For **classic / mixed-mode** classes you need to add `@JsonSerializable()` and the `toJson` method yourself:

```dart
@freezed
@JsonSerializable()
class User with _$User {
  User({required this.id, required this.name});

  @override
  final String id;
  @override
  final String name;

  factory User.fromJson(Map<String, Object?> json) => _$UserFromJson(json);
  Map<String, Object?> toJson() => _$UserToJson(this);
}
```

## Unions: the `runtimeType` discriminator

For sealed unions, the JSON payload needs a discriminator field telling Freezed which variant to instantiate. By default Freezed uses a string field called `runtimeType` whose value matches the constructor name.

```dart
@freezed
sealed class MyResponse with _$MyResponse {
  const factory MyResponse(String a) = MyResponseData;
  const factory MyResponse.special(String a, int b) = MyResponseSpecial;
  const factory MyResponse.error(String message) = MyResponseError;

  factory MyResponse.fromJson(Map<String, Object?> json) =>
      _$MyResponseFromJson(json);
}
```

Maps to:

```json
[
  { "runtimeType": "default", "a": "..." },
  { "runtimeType": "special", "a": "...", "b": 42 },
  { "runtimeType": "error", "message": "..." }
]
```

Note: the **default** (unnamed) constructor gets the discriminator value `"default"`, not the class name. Named constructors use their name as-is.

### Customizing the key and value casing

Per-class via `@Freezed`:

```dart
@Freezed(unionKey: 'type', unionValueCase: FreezedUnionCase.pascal)
sealed class MyResponse with _$MyResponse {
  const factory MyResponse(String a) = MyResponseData;

  @FreezedUnionValue('SpecialCase')
  const factory MyResponse.special(String a, int b) = MyResponseSpecial;

  const factory MyResponse.error(String message) = MyResponseError;

  factory MyResponse.fromJson(Map<String, Object?> json) =>
      _$MyResponseFromJson(json);
}
```

Now the JSON looks like:

```json
[
  { "type": "Default", "a": "..." },
  { "type": "SpecialCase", "a": "...", "b": 42 },
  { "type": "Error", "message": "..." }
]
```

`FreezedUnionCase` values: `none` (raw), `pascal` (`MyVariant`), `kebab` (`my-variant`), `snake` (`my_variant`), `screamingSnake` (`MY_VARIANT`).

Project-wide via `build.yaml`:

```yaml
targets:
  $default:
    builders:
      freezed:
        options:
          union_key: type
          union_value_case: pascal
```

`@FreezedUnionValue('...')` always overrides the class-wide / project-wide casing for that one variant — useful when the API uses an irregular value for one case.

### What if the API doesn't have a discriminator field?

Some APIs don't ship a discriminator and you have to infer the variant from which fields are present. Write a custom converter:

```dart
class MyResponseConverter
    implements JsonConverter<MyResponse, Map<String, dynamic>> {
  const MyResponseConverter();

  @override
  MyResponse fromJson(Map<String, dynamic> json) {
    if (json['runtimeType'] != null) {
      // We serialized this ourselves — round-trip cleanly.
      return MyResponse.fromJson(json);
    }
    if (json.containsKey('message')) {
      return MyResponseError.fromJson(json);
    } else if (json.containsKey('b')) {
      return MyResponseSpecial.fromJson(json);
    } else {
      return MyResponseData.fromJson(json);
    }
  }

  @override
  Map<String, dynamic> toJson(MyResponse data) => data.toJson();
}
```

Apply on the consuming side:

```dart
@freezed
abstract class Wrapper with _$Wrapper {
  const factory Wrapper(@MyResponseConverter() MyResponse response) = _Wrapper;

  factory Wrapper.fromJson(Map<String, Object?> json) => _$WrapperFromJson(json);
}
```

The same converter also works on `List<MyResponse>` fields:

```dart
const factory Wrapper(@MyResponseConverter() List<MyResponse> responses) = _Wrapper;
```

For nested lists to serialize correctly, set `explicit_to_json: true` (per-class via `@JsonSerializable(explicitToJson: true)` or globally in `build.yaml` under `json_serializable` options).

## Generic classes — `genericArgumentFactories`

Generic types like `Result<T>` need a runtime value to deserialize `T`, since Dart erases generics. `genericArgumentFactories: true` makes Freezed emit a `fromJson` that accepts a `T Function(Object?) fromJsonT` argument.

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

Usage:

```dart
final json = jsonDecode(rawString) as Map<String, Object?>;

final response = ApiResponse<User>.fromJson(
  json,
  (data) => User.fromJson(data! as Map<String, Object?>),
);
```

For a project-wide default:

```yaml
# build.yaml
targets:
  $default:
    builders:
      freezed:
        options:
          generic_argument_factories: true
```

### Common pitfalls with generics

- The `fromJsonT` callback typically casts: `(data) => User.fromJson(data! as Map<String, Object?>)`.
- For primitive `T` (e.g. `ApiResponse<String>`), the callback is just `(data) => data as String`.
- For `T = List<X>`, the callback maps: `(data) => (data as List).map((e) => X.fromJson(e as Map<String, Object?>)).toList()`.

`toJson` for generic classes also needs a callback:

```dart
final encoded = response.toJson((value) => value.toJson());
```

## `@JsonKey` patterns

Anything you put in `@JsonKey(...)` on a constructor parameter is forwarded to the generated field, so all standard `json_serializable` options work:

```dart
@freezed
abstract class User with _$User {
  const factory User({
    required String id,
    @JsonKey(name: 'full_name') required String fullName,
    @JsonKey(defaultValue: 0) required int age,
    @JsonKey(includeFromJson: false, includeToJson: false) String? cachedHash,
    @JsonKey(fromJson: _epochToDate, toJson: _dateToEpoch) DateTime? createdAt,
  }) = _User;

  factory User.fromJson(Map<String, Object?> json) => _$UserFromJson(json);
}

DateTime? _epochToDate(int? epoch) =>
    epoch == null ? null : DateTime.fromMillisecondsSinceEpoch(epoch);
int? _dateToEpoch(DateTime? date) => date?.millisecondsSinceEpoch;
```

**Important Freezed-3 / json_annotation note**: `@JsonKey(ignore: true)` is deprecated. Use `includeFromJson: false, includeToJson: false` instead — it's strictly more expressive (you can ignore in only one direction) and is what newer `json_annotation` recommends.

## Class-level `@JsonSerializable` options

To set options for one class only, place `@JsonSerializable(...)` on the **factory constructor**:

```dart
@freezed
abstract class Wrapper with _$Wrapper {
  @JsonSerializable(explicitToJson: true)
  const factory Wrapper(Inner inner) = _Wrapper;

  factory Wrapper.fromJson(Map<String, Object?> json) => _$WrapperFromJson(json);
}
```

For project-wide options, configure `build.yaml`:

```yaml
targets:
  $default:
    builders:
      json_serializable:
        options:
          explicit_to_json: true
          any_map: true
          field_rename: snake
          create_factory: true
          create_to_json: true
```

`field_rename` is especially useful — sets default snake_case mapping for all fields without per-field `@JsonKey(name:)`.

## Checklist for "fromJson / toJson isn't being generated"

When a user reports this, walk through these in order:

1. Is `part 'foo.g.dart';` present (in addition to `part 'foo.freezed.dart';`)?
2. Is `json_serializable` in `dev_dependencies`?
3. Does `factory Foo.fromJson(...)` use `=>` arrow syntax? (Freezed only generates `toJson` if it does.)
4. For classic classes: is `@JsonSerializable()` annotation present and is `Map<String, Object?> toJson() => _$FooToJson(this);` declared?
5. Was `build_runner` actually run after the change? (`dart run build_runner build -d`)
6. Are there generation errors hiding above the fold? Check the build_runner output for errors before warnings.

## Pitfall: nested Freezed objects in `toJson` produce maps but get serialized as type names

Symptom: `jsonEncode(myObj)` produces something like `"Instance of 'Inner'"` instead of a nested map.

Cause: `json_serializable` defaults to `explicit_to_json: false`, which means `toJson` for nested objects calls `obj.toString()` rather than `obj.toJson()`.

Fix: enable `explicit_to_json: true` either per-class or globally (see "Class-level `@JsonSerializable` options" above).
