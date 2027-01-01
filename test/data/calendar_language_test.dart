import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/data/repositories/calendar_repository.dart';
import 'package:moonfin/data/services/plugin_sync_service.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:server_core/server_core.dart';

class _Client extends Fake implements MediaServerClient {
  _Client(this.baseUrl);

  @override
  final String baseUrl;
  @override
  String? get accessToken => 'token';
  @override
  ServerType get serverType => ServerType.jellyfin;
  @override
  DeviceInfo get deviceInfo =>
      const DeviceInfo(id: 'id', name: 'n', appName: 'a', appVersion: '1');
}

class _Prefs extends Fake implements UserPreferences {
  String language = '';

  @override
  T get<T>(Preference<T> preference) =>
      preference == UserPreferences.metadataLanguage
      ? language as T
      : preference.defaultValue;
}

class _Sync extends Fake implements PluginSyncService {
  @override
  bool get metadataLanguageAvailable => true;
}

void main() {
  test('the calendar is asked in the metadata language, when one is set', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final asked = <String?>[];
    server.listen((request) {
      if (request.uri.path.endsWith('Sonarr/Calendar')) {
        asked.add(request.uri.queryParameters['language']);
      }
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(const []))
        ..close();
    });
    final prefs = _Prefs();
    GetIt.instance
      ..registerSingleton<UserPreferences>(prefs)
      ..registerSingleton<PluginSyncService>(_Sync());
    final repo = CalendarRepository(_Client('http://127.0.0.1:${server.port}'));
    addTearDown(() async {
      repo.dispose();
      await GetIt.instance.reset();
      await server.close(force: true);
    });

    Future<void> load() =>
        repo.load(start: DateTime(2026, 11), end: DateTime(2026, 12));
    await load();
    prefs.language = 'en';
    // Another language isn't served from the cached answer.
    await load();
    await load();

    expect(asked, [null, 'en']);
  });
}
