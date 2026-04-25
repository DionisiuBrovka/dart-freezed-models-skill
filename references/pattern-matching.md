# Pattern matching with Freezed unions

In Freezed 3.x, `.when` / `.map` and their variants are gone. Pattern matching with `switch` is the way. This reference covers the idioms, the tradeoffs, and the migrations from each old method.

## Why `sealed` matters

When a Freezed class is `sealed`, the Dart compiler enforces **exhaustiveness** in `switch`: handling every variant or having a wildcard is required, and adding a new variant later breaks every `switch` until you handle the new case. This is exactly the discipline that `.when` enforced at runtime — except now it's at compile time, with better error messages.

This is the main reason Freezed 3.x deprecated `.when` / `.map`: Dart's built-in patterns are strictly more capable.

## Switch expression vs switch statement

**Expression** (returns a value):

```dart
final label = switch (state) {
  Loading() => 'Loading…',
  Loaded(:final items) => '${items.length} items',
  Error(:final message) => 'Failed: $message',
};
```

**Statement** (runs side effects):

```dart
switch (state) {
  case Loading():
    showSpinner();
  case Loaded(:final items):
    renderItems(items);
  case Error(:final message):
    showSnackbar(message);
}
```

Both are exhaustive on a sealed class. Use the expression form when you're producing a value (the type-checker forces you to handle every case); use the statement form when you're triggering side effects.

## Destructuring properties

Freezed unions get pattern destructuring for free thanks to the generated getters:

```dart
@freezed
sealed class Event with _$Event {
  const factory Event.click(int x, int y) = ClickEvent;
  const factory Event.scroll(double delta) = ScrollEvent;
  const factory Event.key({required String code, bool shift}) = KeyEvent;
}
```

```dart
final summary = switch (event) {
  // Positional fields are exposed as `field0`, `field1`, ... when not named —
  // but in practice you'll define them as named in the factory anyway.
  ClickEvent(:final x, :final y) => 'click at ($x, $y)',
  ScrollEvent(:final delta) => 'scroll $delta',
  KeyEvent(:final code, :final shift) => '${shift ? "Shift+" : ""}$code',
};
```

The `:final x` shorthand is equivalent to `x: final x` — it binds the property `x` to a local named `x`. Rename if you need: `KeyEvent(code: final keyCode)`.

## Wildcards and partial matches

To handle only some variants and lump the rest:

```dart
final retryable = switch (state) {
  Error() => true,
  _ => false,
};
```

The `_` (wildcard) pattern matches anything. Use it as the fallback case in switches that don't cover every variant.

## Guards (when clauses)

Add a condition to a case with `when`:

```dart
final label = switch (state) {
  Loaded(:final items) when items.isEmpty => 'Nothing here yet',
  Loaded(:final items) => '${items.length} items',
  Loading() => 'Loading…',
  Error(:final message) => 'Failed: $message',
};
```

Guards happen after the type pattern matches; if the guard is false, the next case is tried.

## `if`-`case` for one-off matches

When you only care about one variant, don't bother with `switch`:

```dart
if (state case Error(:final message)) {
  log('error: $message');
}

// negation:
if (state case! Loaded()) {
  return; // only continue if loaded
}
```

This replaces `whenOrNull` and `mapOrNull` cleanly.

## Migrating each old method

### `.when(...)` → `switch` with destructuring

```dart
// Before
state.when(
  loading: () => 'Loading',
  loaded: (items) => '${items.length} items',
  error: (msg) => 'Error: $msg',
);

// After
switch (state) {
  Loading() => 'Loading',
  Loaded(:final items) => '${items.length} items',
  Error(:final msg) => 'Error: $msg',
}
```

### `.map(...)` → same `switch`

`map` passed the variant instance as a whole. With `switch` you can either destructure (like above) or bind the whole instance:

```dart
// Before
state.map(
  loaded: (loaded) => loaded.copyWith(refreshing: true),
  loading: (loading) => loading,
  error: (error) => error,
);

// After
switch (state) {
  case final Loaded loaded: state = loaded.copyWith(refreshing: true);
  case final Loading _: break;
  case final Error _: break;
}
```

### `.maybeWhen(orElse: ...)` → `switch` with `_`

```dart
// Before
state.maybeWhen(
  loaded: (items) => items.length,
  orElse: () => 0,
);

// After
switch (state) {
  Loaded(:final items) => items.length,
  _ => 0,
}
```

### `.whenOrNull` / `.mapOrNull` → `if`-`case` or `switch` with `_ => null`

```dart
// Before
final items = state.whenOrNull(loaded: (items) => items);

// After (option 1: switch expression)
final items = switch (state) {
  Loaded(:final items) => items,
  _ => null,
};

// After (option 2: if-case)
List<Item>? items;
if (state case Loaded(items: final loaded)) items = loaded;
```

The `if`-case form is cleaner when you only care about one variant.

## `==`/`hashCode` and pattern matching

Pattern matching uses `==` under the hood when you compare with values. Freezed-generated `==` is value-based for `@freezed` classes, so this works:

```dart
final isLoading = state == const HomeState.loading();
```

But for unions, prefer the type pattern — it's clearer and doesn't require constructing a comparison value:

```dart
final isLoading = state is Loading;
// or
if (state case Loading()) { /* ... */ }
```

## Common idioms in BLoC / Riverpod

### Returning a Widget from state

```dart
Widget build(BuildContext context) {
  final state = context.watch<HomeBloc>().state;
  return switch (state) {
    HomeInitialState() => const SizedBox.shrink(),
    HomeLoadingState() => const CircularProgressIndicator(),
    HomeLoadedState(:final items) => HomeListView(items: items),
    HomeErrorState(:final message) => ErrorView(message: message),
  };
}
```

The compiler enforces that you've handled every variant. Add a new state to the union and this `build` becomes a compile error until you update it.

### Reducing in a Bloc handler

```dart
on<HomeEvent>((event, emit) async {
  switch (event) {
    case HomeFetchEvent():
      emit(const HomeLoadingState());
      final items = await repo.fetch();
      emit(HomeLoadedState(items: items));
    case HomeRefreshEvent():
      // ...
  }
});
```

### Riverpod / freezed providers

```dart
final result = ref.watch(userProvider);
return switch (result) {
  AsyncData(:final value) => Text(value.name),
  AsyncError(:final error) => Text('$error'),
  AsyncLoading() => const CircularProgressIndicator(),
  _ => const SizedBox(),
};
```

## When to keep using `is` / casts (rarely)

`switch` and `if`-case cover almost every case. The only time `is` is genuinely better is in conditional expressions where you don't want to bind anything:

```dart
final hasData = state is Loaded;
```

Don't use `is` followed by manual cast (`if (state is Loaded) { ...(state as Loaded).items... }`) — pattern matching always reads better:

```dart
if (state case Loaded(:final items)) {
  // items is in scope, fully typed
}
```

## Pitfalls

- **Forgetting `()` after the type pattern**: `case Loading:` without parens is a syntax error — write `case Loading():`.
- **Over-destructuring**: if you only need to detect the variant, don't bind fields you won't use. `case Loaded():` is fine.
- **`switch` on a non-sealed class** loses exhaustiveness checking — make sure the parent is `sealed`. The `freezed_lint` plugin warns about missing `sealed` keyword.
- **Public-ness of variants**: pattern matching by name requires the variant type (e.g. `Loaded`) to be importable from where the `switch` is. That's why Freezed-3 idioms favor public names over `_Loaded`.
