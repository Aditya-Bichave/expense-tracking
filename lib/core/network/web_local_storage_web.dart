import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:expense_tracker/core/network/supabase_config.dart';
import 'package:web/web.dart' as web;

class WebLocalStorage extends LocalStorage {
  final String _key = SupabaseConfig.supabasePersistSessionKey;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async {
    return web.window.localStorage.getItem(_key) != null;
  }

  @override
  Future<String?> accessToken() async {
    return web.window.localStorage.getItem(_key);
  }

  @override
  Future<void> removePersistedSession() async {
    web.window.localStorage.removeItem(_key);
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    web.window.localStorage.setItem(_key, persistSessionString);
  }
}

LocalStorage getWebLocalStorage() => WebLocalStorage();
