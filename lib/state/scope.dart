import 'package:flutter/widgets.dart';

import 'app_state.dart';

/// Доступ к состоянию из любого виджета: `AppScope.of(context)` перестраивает
/// виджет при изменениях, `AppScope.read(context)` — нет.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
