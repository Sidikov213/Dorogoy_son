import 'package:shared_preferences/shared_preferences.dart';

/// Где лежит состояние приложения. В тестах подменяется памятью.
abstract class Store {
  Future<String?> read();
  Future<void> write(String json);
}

class PrefsStore implements Store {
  static const _key = 'dorogoy_son_state_v1';

  @override
  Future<String?> read() async => (await SharedPreferences.getInstance()).getString(_key);

  @override
  Future<void> write(String json) async => (await SharedPreferences.getInstance()).setString(_key, json);
}

class MemoryStore implements Store {
  MemoryStore([this.value]);
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String json) async => value = json;
}
