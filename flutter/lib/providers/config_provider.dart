import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../vault/models/auth_chain.dart';

class AppConfig extends ChangeNotifier {
  bool _closeToTray = false;
  bool _lockOnHide = true;
  bool _alwaysOnTop = false;
  double _zoom = 1.0;
  int _backupScheduleHours = 0;
  bool _autoStart = false;
  bool _startMinimized = false;
  int _autoLockMinutes = 5;
  int _clipboardClearSeconds = 10;
  AuthChain _authChain = const AuthChain();
  String _configDir = '';
  String _themeMode = 'dark';

  bool get closeToTray => _closeToTray;
  bool get lockOnHide => _lockOnHide;
  bool get alwaysOnTop => _alwaysOnTop;
  double get zoom => _zoom;
  int get backupScheduleHours => _backupScheduleHours;
  bool get autoStart => _autoStart;
  bool get startMinimized => _startMinimized;
  int get autoLockMinutes => _autoLockMinutes;
  int get clipboardClearSeconds => _clipboardClearSeconds;
  AuthChain get authChain => _authChain;
  ThemeMode get themeMode => _themeMode == 'light' ? ThemeMode.light : ThemeMode.dark;

  void setCloseToTray(bool v) { _closeToTray = v; notifyListeners(); _saveSync(); }
  void setLockOnHide(bool v) { _lockOnHide = v; notifyListeners(); _saveSync(); }
  void setAlwaysOnTop(bool v) { _alwaysOnTop = v; notifyListeners(); _saveSync(); }
  void setZoom(double v) { _zoom = v; notifyListeners(); _saveSync(); }
  void setBackupSchedule(int v) { _backupScheduleHours = v; notifyListeners(); _saveSync(); }
  void setAutoStart(bool v) { _autoStart = v; notifyListeners(); _saveSync(); }
  void setStartMinimized(bool v) { _startMinimized = v; notifyListeners(); _saveSync(); }
  void setAutoLockMinutes(int v) { _autoLockMinutes = v; notifyListeners(); _saveSync(); }
  void setClipboardClearSeconds(int v) { _clipboardClearSeconds = v; notifyListeners(); _saveSync(); }
  void setAuthChain(AuthChain v) { _authChain = v; notifyListeners(); _saveSync(); }
  void setThemeMode(ThemeMode v) { _themeMode = v == ThemeMode.light ? 'light' : 'dark'; notifyListeners(); _saveSync(); }

  Future<void> load() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      _configDir = dir.path;
      final file = File('$_configDir/app_config.json');
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        _closeToTray = data['close_to_tray'] as bool? ?? false;
        _lockOnHide = data['lock_on_hide'] as bool? ?? true;
        _alwaysOnTop = data['always_on_top'] as bool? ?? false;
        _zoom = (data['zoom'] as num?)?.toDouble() ?? 1.0;
        _backupScheduleHours = data['backup_schedule_hours'] as int? ?? 0;
        _autoStart = data['auto_start'] as bool? ?? false;
        _startMinimized = data['start_minimized'] as bool? ?? false;
        _autoLockMinutes = data['auto_lock_minutes'] as int? ?? 5;
        _clipboardClearSeconds = data['clipboard_clear_seconds'] as int? ?? 10;
        if (data['auth_chain'] != null) {
          _authChain = AuthChain.fromJson(data['auth_chain'] as Map<String, dynamic>);
        }
        _themeMode = data['theme_mode'] as String? ?? 'dark';
      }
    } catch (_) {}
  }

  void _saveSync() {
    if (_configDir.isEmpty) return;
    try {
      final file = File('$_configDir/app_config.json');
      file.writeAsStringSync(jsonEncode({
        'close_to_tray': _closeToTray,
        'lock_on_hide': _lockOnHide,
        'always_on_top': _alwaysOnTop,
        'zoom': _zoom,
        'backup_schedule_hours': _backupScheduleHours,
        'auto_start': _autoStart,
        'start_minimized': _startMinimized,
        'auto_lock_minutes': _autoLockMinutes,
        'clipboard_clear_seconds': _clipboardClearSeconds,
        'auth_chain': _authChain.toJson(),
        'theme_mode': _themeMode,
      }));
    } catch (_) {}
  }
}