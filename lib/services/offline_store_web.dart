import 'package:web/web.dart' as web;

Future<String?> readOfflineValue(String key) async =>
    web.window.localStorage.getItem(key);
Future<void> writeOfflineValue(String key, String value) async {
  web.window.localStorage.setItem(key, value);
}

Future<void> deleteOfflineValue(String key) async {
  web.window.localStorage.removeItem(key);
}
