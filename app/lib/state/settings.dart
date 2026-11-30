import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/looks.dart';

enum PcView { cards, table }

/// User settings, saved on the device.
class AppSettings extends ChangeNotifier {
  AppSettings._(this._prefs);

  final SharedPreferences? _prefs;

  /// Settings that are not saved anywhere (tests and previews).
  AppSettings.memory({LookId look = LookId.calm}) : _prefs = null {
    _look = look;
  }

  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    final s = AppSettings._(p);
    s._look = LookId.values.asNameMap()[p.getString('look')] ?? LookId.calm;
    s._approvals = p.getBool('interrupt.approvals') ?? true;
    s._errors = p.getBool('interrupt.errors') ?? true;
    s._finished = p.getBool('interrupt.finished') ?? false;
    s._sound = p.getBool('sound') ?? false;
    s._pcView = p.getString('pcView') == 'table' ? PcView.table : PcView.cards;
    return s;
  }

  LookId _look = LookId.calm;
  bool _approvals = true;
  bool _errors = true;
  bool _finished = false;
  bool _sound = false;
  PcView _pcView = PcView.cards;

  LookId get look => _look;
  bool get interruptApprovals => _approvals;
  bool get interruptErrors => _errors;

  /// Off by default: finished work only goes to the feed and Finished today.
  bool get interruptFinished => _finished;
  bool get sound => _sound;
  PcView get pcView => _pcView;

  set look(LookId v) {
    _look = v;
    _prefs?.setString('look', v.name);
    notifyListeners();
  }

  set interruptApprovals(bool v) {
    _approvals = v;
    _prefs?.setBool('interrupt.approvals', v);
    notifyListeners();
  }

  set interruptErrors(bool v) {
    _errors = v;
    _prefs?.setBool('interrupt.errors', v);
    notifyListeners();
  }

  set interruptFinished(bool v) {
    _finished = v;
    _prefs?.setBool('interrupt.finished', v);
    notifyListeners();
  }

  set sound(bool v) {
    _sound = v;
    _prefs?.setBool('sound', v);
    notifyListeners();
  }

  set pcView(PcView v) {
    _pcView = v;
    _prefs?.setString('pcView', v.name);
    notifyListeners();
  }
}
