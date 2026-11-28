import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kDefaultModel = 'gemini-3.5-flash-lite';

class SettingsStore extends ChangeNotifier {
  static const _secure = FlutterSecureStorage();
  late SharedPreferences _prefs;

  String apiKey = '';
  String model = kDefaultModel;
  String userName = '';
  bool autoAi = true;
  bool notifications = true;
  int pollSeconds = 2;
  int cpuAlert = 90;
  int ramAlert = 90;
  int focusMinutes = 25;
  int breakMinutes = 5;
  int workStartHour = 9;
  int workEndHour = 18;
  bool onboarded = false;
  String themeMode = 'light'; // light | dark | system

  bool get hasKey => apiKey.trim().isNotEmpty;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    try {
      apiKey = await _secure.read(key: 'gemini_api_key') ?? '';
    } catch (_) {
      apiKey = '';
    }
    model = _prefs.getString('model') ?? kDefaultModel;
    if (model.trim().isEmpty) model = kDefaultModel;
    userName = _prefs.getString('userName') ?? '';
    autoAi = _prefs.getBool('autoAi') ?? true;
    notifications = _prefs.getBool('notifications') ?? true;
    pollSeconds = _prefs.getInt('pollSeconds') ?? 2;
    cpuAlert = _prefs.getInt('cpuAlert') ?? 90;
    ramAlert = _prefs.getInt('ramAlert') ?? 90;
    focusMinutes = _prefs.getInt('focusMinutes') ?? 25;
    breakMinutes = _prefs.getInt('breakMinutes') ?? 5;
    workStartHour = _prefs.getInt('workStartHour') ?? 9;
    workEndHour = _prefs.getInt('workEndHour') ?? 18;
    onboarded = _prefs.getBool('onboarded') ?? false;
    themeMode = _prefs.getString('themeMode') ?? 'light';
  }

  Future<void> setApiKey(String v) async {
    apiKey = v.trim();
    await _secure.write(key: 'gemini_api_key', value: apiKey);
    notifyListeners();
  }

  Future<void> setModel(String v) async {
    model = v.trim().isEmpty ? kDefaultModel : v.trim();
    await _prefs.setString('model', model);
    notifyListeners();
  }

  Future<void> setThemeMode(String v) async {
    themeMode = v;
    await _prefs.setString('themeMode', v);
    notifyListeners();
  }

  Future<void> setUserName(String v) async {
    userName = v.trim();
    await _prefs.setString('userName', userName);
    notifyListeners();
  }

  Future<void> setBool(String key, bool v) async {
    switch (key) {
      case 'autoAi':
        autoAi = v;
      case 'notifications':
        notifications = v;
      case 'onboarded':
        onboarded = v;
    }
    await _prefs.setBool(key, v);
    notifyListeners();
  }

  Future<void> setInt(String key, int v) async {
    switch (key) {
      case 'pollSeconds':
        pollSeconds = v;
      case 'cpuAlert':
        cpuAlert = v;
      case 'ramAlert':
        ramAlert = v;
      case 'focusMinutes':
        focusMinutes = v;
      case 'breakMinutes':
        breakMinutes = v;
      case 'workStartHour':
        workStartHour = v;
      case 'workEndHour':
        workEndHour = v;
    }
    await _prefs.setInt(key, v);
    notifyListeners();
  }

  Map<String, dynamic> exportPrefs() => {
        'model': model,
        'userName': userName,
        'autoAi': autoAi,
        'notifications': notifications,
        'pollSeconds': pollSeconds,
        'cpuAlert': cpuAlert,
        'ramAlert': ramAlert,
        'focusMinutes': focusMinutes,
        'breakMinutes': breakMinutes,
        'workStartHour': workStartHour,
        'workEndHour': workEndHour,
      };

  Future<void> importPrefs(Map<String, dynamic> m) async {
    if (m['model'] is String) await setModel(m['model']);
    if (m['userName'] is String) await setUserName(m['userName']);
    for (final k in ['autoAi', 'notifications']) {
      if (m[k] is bool) await setBool(k, m[k]);
    }
    for (final k in ['pollSeconds', 'cpuAlert', 'ramAlert', 'focusMinutes', 'breakMinutes', 'workStartHour', 'workEndHour']) {
      if (m[k] is int) await setInt(k, m[k]);
    }
  }
}
