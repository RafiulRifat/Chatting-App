import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'light_mode.dart';
import 'dark_mode.dart';

class ThemeProvider extends ChangeNotifier {
  ThemeProvider() {
    _load();
  }
  bool isDarkMode = false, bangla = false;
  ThemeData get themeData => isDarkMode ? darkMode : lightMode;
  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    isDarkMode = p.getBool('dark') ?? false;
    bangla = p.getBool('bn') ?? false;
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    isDarkMode = !isDarkMode;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('dark', isDarkMode);
  }

  Future<void> language(bool on) async {
    bangla = on;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('bn', on);
  }
}
