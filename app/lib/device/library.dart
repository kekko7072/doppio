import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/macro.dart';
import '../core/profile.dart';

/// Profiles and macros kept on the phone.
class Library {
  Library._(this._prefs, this.builtIn);

  static const builtInIds = ['keyboard', 'mouse', 'gamepad', 'gps'];
  final SharedPreferences _prefs;
  final List<Profile> builtIn;
  final custom = <Profile>[];
  final macros = <Macro>[];
  final _customJson = <String, String>{};

  /// The port the user picked for the MCP server, or null for the usual one.
  int? get agentPort => _prefs.getInt('agentPort');
  Future<void> setAgentPort(int port) => _prefs.setInt('agentPort', port);

  static Future<Library> load() async {
    final lib = Library._(await SharedPreferences.getInstance(), [
      for (final id in builtInIds)
        Profile.fromJson(jsonDecode(await rootBundle.loadString('assets/profiles/$id.json')) as Map<String, dynamic>),
    ]);
    for (final text in lib._prefs.getStringList('profiles') ?? <String>[]) {
      try {
        lib._remember(text);
      } on Exception {
        continue; // An entry this version cannot read must not block startup.
      }
    }
    for (final text in lib._prefs.getStringList('macros') ?? <String>[]) {
      try {
        lib.macros.add(Macro.fromJson(jsonDecode(text) as Map<String, dynamic>));
      } on Exception {
        continue;
      }
    }
    return lib;
  }

  Profile _remember(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw ProfileException('This is not valid JSON');
    }
    if (json is! Map<String, dynamic>) throw ProfileException('A profile must be a JSON object');
    final p = Profile.fromJson(json);
    if (builtInIds.contains(p.id)) throw ProfileException('"${p.id}" is the ID of a built-in profile');
    custom.removeWhere((c) => c.id == p.id);
    custom.add(p);
    _customJson[p.id] = text;
    return p;
  }

  String? source(Profile p) => _customJson[p.id];

  Future<Profile> addProfile(String text) async {
    final p = _remember(text);
    await _saveProfiles();
    return p;
  }

  Future<void> removeProfile(Profile p) async {
    custom.remove(p);
    _customJson.remove(p.id);
    await _saveProfiles();
  }

  Future<void> _saveProfiles() => _prefs.setStringList('profiles', _customJson.values.toList());

  Future<void> addMacro(Macro m) {
    macros.add(m);
    return _saveMacros();
  }

  Future<void> removeMacro(Macro m) {
    macros.remove(m);
    return _saveMacros();
  }

  Future<void> _saveMacros() =>
      _prefs.setStringList('macros', [for (final m in macros) jsonEncode(m.toJson())]);
}
