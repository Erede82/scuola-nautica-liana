/// Festività nazionali italiane (solo segnalazione calendario).
///
/// Pasqua: algoritmo di Meeus/Jones/Butcher (Gregoriano).
/// Le festività locali/patronali NON sono qui — vedere [LocalHolidayOverrides].
class ItalianNationalHoliday {
  const ItalianNationalHoliday({
    required this.date,
    required this.name,
  });

  final DateTime date;
  final String name;
}

/// Override locali/patronali (configurabili; default vuoto).
abstract final class LocalHolidayOverrides {
  /// Aggiungere qui date locali senza trattarle come nazionali.
  static const List<ItalianNationalHoliday> entries = [];
}

abstract final class ItalianNationalHolidays {
  static DateTime _d(int y, int m, int day) => DateTime(y, m, day);

  /// Pasqua (domenica) per [year].
  static DateTime easterSunday(int year) {
    final a = year % 19;
    final b = year ~/ 100;
    final c = year % 100;
    final d = b ~/ 4;
    final e = b % 4;
    final f = (b + 8) ~/ 25;
    final g = (b - f + 1) ~/ 3;
    final h = (19 * a + b - d - g + 15) % 30;
    final i = c ~/ 4;
    final k = c % 4;
    final l = (32 + 2 * e + 2 * i - h - k) % 7;
    final m = (a + 11 * h + 22 * l) ~/ 451;
    final month = (h + l - 7 * m + 114) ~/ 31;
    final day = ((h + l - 7 * m + 114) % 31) + 1;
    return DateTime(year, month, day);
  }

  static DateTime easterMonday(int year) =>
      easterSunday(year).add(const Duration(days: 1));

  static List<ItalianNationalHoliday> forYear(int year) {
    final easter = easterSunday(year);
    final list = <ItalianNationalHoliday>[
      ItalianNationalHoliday(date: _d(year, 1, 1), name: 'Capodanno'),
      ItalianNationalHoliday(date: _d(year, 1, 6), name: 'Epifania'),
      ItalianNationalHoliday(date: easter, name: 'Pasqua'),
      ItalianNationalHoliday(
        date: easter.add(const Duration(days: 1)),
        name: 'Lunedì dell’Angelo',
      ),
      ItalianNationalHoliday(date: _d(year, 4, 25), name: 'Liberazione'),
      ItalianNationalHoliday(date: _d(year, 5, 1), name: 'Festa del Lavoro'),
      ItalianNationalHoliday(
        date: _d(year, 6, 2),
        name: 'Festa della Repubblica',
      ),
      ItalianNationalHoliday(date: _d(year, 8, 15), name: 'Ferragosto'),
      ItalianNationalHoliday(date: _d(year, 11, 1), name: 'Ognissanti'),
      ItalianNationalHoliday(
        date: _d(year, 12, 8),
        name: 'Immacolata Concezione',
      ),
      ItalianNationalHoliday(date: _d(year, 12, 25), name: 'Natale'),
      ItalianNationalHoliday(date: _d(year, 12, 26), name: 'Santo Stefano'),
    ];
    return list;
  }

  static ItalianNationalHoliday? nationalOn(DateTime day) {
    final d0 = DateTime(day.year, day.month, day.day);
    for (final h in forYear(d0.year)) {
      if (h.date.year == d0.year &&
          h.date.month == d0.month &&
          h.date.day == d0.day) {
        return h;
      }
    }
    return null;
  }

  static ItalianNationalHoliday? localOn(DateTime day) {
    final d0 = DateTime(day.year, day.month, day.day);
    for (final h in LocalHolidayOverrides.entries) {
      if (h.date.year == d0.year &&
          h.date.month == d0.month &&
          h.date.day == d0.day) {
        return h;
      }
    }
    return null;
  }

  /// Prima festività nazionale, altrimenti locale.
  static ItalianNationalHoliday? on(DateTime day) =>
      nationalOn(day) ?? localOn(day);
}
