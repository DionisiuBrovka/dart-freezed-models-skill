// Sealed union for state machines (BLoC / Cubit / Riverpod / Notifier state).
//
// Usage:
//   1. Copy this file, rename `HomeState` and the file.
//   2. Replace variants with your states.
//   3. Run: dart run build_runner build -d
//
// Notes:
//   - `sealed` enables exhaustive `switch` checking — adding a new variant
//     becomes a compile error in every consumer until handled.
//   - Variant names are PUBLIC (HomeLoadingState, not _Loading) so pattern
//     matching works from other files.
//   - JSON is omitted here because state is usually transient. If you need
//     persistence, add `part 'home_state.g.dart';` and a fromJson factory.

import 'package:freezed_annotation/freezed_annotation.dart';

part 'home_state.freezed.dart';

@freezed
sealed class HomeState with _$HomeState {
  const factory HomeState.initial() = HomeInitialState;
  const factory HomeState.loading() = HomeLoadingState;
  const factory HomeState.loaded({
    required List<String> items,
    @Default(false) bool refreshing,
  }) = HomeLoadedState;
  const factory HomeState.error({required String message}) = HomeErrorState;
}

// Consumer example — pattern matching with switch:
//
// Widget build(BuildContext context, HomeState state) {
//   return switch (state) {
//     HomeInitialState() => const SizedBox.shrink(),
//     HomeLoadingState() => const CircularProgressIndicator(),
//     HomeLoadedState(:final items, :final refreshing) =>
//         ListView(/* ... */),
//     HomeErrorState(:final message) => Text(message),
//   };
// }
