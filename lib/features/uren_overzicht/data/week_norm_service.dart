import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_service.dart';

/// Het aantal uren per week dat de ingelogde medewerker volgens zijn rooster
/// in Ridder hoort te werken (bv. 16 voor "Rooster 16 uur (ma/do)").
///
/// Route: medewerker → `/projects/timetableoffsets` (nieuwste rooster met
/// startdatum tot en met vandaag) → `/projects/timetableworkdays` van dat
/// rooster (de dagen van de cyclus) → `/projects/workdays` (standaarduren per
/// werkdagsoort). Cyclus van 7 dagen = één week. Lukt dat niet, dan geldt
/// [standaardMinuten] (40 uur).
class WeekNormService {
  WeekNormService._();
  static final instance = WeekNormService._();

  static const standaardMinuten = 40 * 60;

  int? _cacheId;
  int? _cacheMinuten;
  Future<int>? _bezig;

  /// De weeknorm in minuten. Wordt per medewerker onthouden tot de app sluit
  /// of [reset] wordt aangeroepen.
  Future<int> weekNormMinuten() {
    final id = AuthService.instance.currentMechanicId;
    if (id == null) return Future.value(standaardMinuten);
    if (_cacheId == id && _cacheMinuten != null) {
      return Future.value(_cacheMinuten);
    }
    return _bezig ??= _haal(id).whenComplete(() => _bezig = null);
  }

  /// Direct beschikbare waarde (of 40 uur zolang die nog niet geladen is).
  int get huidigeMinuten =>
      _cacheId == AuthService.instance.currentMechanicId
      ? (_cacheMinuten ?? standaardMinuten)
      : standaardMinuten;

  void reset() {
    _cacheId = null;
    _cacheMinuten = null;
  }

  Future<int> _haal(int medewerker) async {
    try {
      final minuten = await _berekenUitRooster(medewerker);
      if (minuten != null && minuten > 0) {
        _cacheId = medewerker;
        _cacheMinuten = minuten;
        return minuten;
      }
    } catch (e) {
      debugPrint('[weeknorm] rooster ophalen mislukt: $e');
    }
    return standaardMinuten;
  }

  Future<int?> _berekenUitRooster(int medewerker) async {
    final dio = ApiClient.instance.dio;

    final offsets = await dio.get(
      '/projects/timetableoffsets',
      queryParameters: {
        'page': 1,
        'size': 50,
        'filter': 'employee.id[eq]$medewerker',
      },
    );
    final vandaag = DateTime.now();
    Map<String, dynamic>? gekozen;
    DateTime? gekozenStart;
    for (final o in _lijst(offsets.data)) {
      final start = DateTime.tryParse(o['startdate'] as String? ?? '');
      if (start == null || start.isAfter(vandaag)) continue;
      if (gekozenStart == null || start.isAfter(gekozenStart)) {
        gekozen = o;
        gekozenStart = start;
      }
    }
    final roosterId = (gekozen?['timetable'] as Map?)?['id'] as int?;
    if (roosterId == null) return null;

    final dagen = await dio.get(
      '/projects/timetableworkdays',
      queryParameters: {
        'page': 1,
        'size': 200,
        'filter': 'timetable.id[eq]$roosterId',
      },
    );
    final cyclus = [
      for (final d in _lijst(dagen.data))
        if (((d['timetable'] as Map?)?['id']) == roosterId)
          (d['workday'] as Map?)?['id'] as int?,
    ].whereType<int>().toList();
    if (cyclus.isEmpty) return null;

    final soorten = await dio.get(
      '/projects/workdays',
      queryParameters: {'page': 1, 'size': 50},
    );
    final perSoort = {
      for (final w in _lijst(soorten.data))
        w['id'] as int: _hhmm(w['defaulthours']),
    };
    final totaal = cyclus.fold<int>(0, (s, id) => s + (perSoort[id] ?? 0));
    // Een cyclus van 7 dagen is één week; anders omrekenen naar een week.
    return (totaal * 7 / cyclus.length).round();
  }

  static List<Map<String, dynamic>> _lijst(dynamic raw) {
    final l = raw is List ? raw : (raw is Map ? raw['data'] : null);
    return (l as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
  }

  static int _hhmm(Object? raw) {
    final d = (raw?.toString() ?? '').split(':');
    if (d.length < 2) return 0;
    return (int.tryParse(d[0]) ?? 0) * 60 + (int.tryParse(d[1]) ?? 0);
  }
}
