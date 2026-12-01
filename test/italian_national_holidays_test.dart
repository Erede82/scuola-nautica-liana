import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/utils/italian_national_holidays.dart';

void main() {
  group('ItalianNationalHolidays', () {
    test('festività fisse 2026', () {
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 1, 1))?.name,
        'Capodanno',
      );
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 1, 6))?.name,
        'Epifania',
      );
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 4, 25))?.name,
        'Liberazione',
      );
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 5, 1))?.name,
        'Festa del Lavoro',
      );
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 6, 2))?.name,
        'Festa della Repubblica',
      );
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 8, 15))?.name,
        'Ferragosto',
      );
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 11, 1))?.name,
        'Ognissanti',
      );
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 12, 8))?.name,
        'Immacolata Concezione',
      );
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 12, 25))?.name,
        'Natale',
      );
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 12, 26))?.name,
        'Santo Stefano',
      );
    });

    test('Pasqua e Lunedì dell’Angelo 2026 (5–6 aprile)', () {
      final easter = ItalianNationalHolidays.easterSunday(2026);
      expect(easter, DateTime(2026, 4, 5));
      expect(ItalianNationalHolidays.easterMonday(2026), DateTime(2026, 4, 6));
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 4, 5))?.name,
        'Pasqua',
      );
      expect(
        ItalianNationalHolidays.on(DateTime(2026, 4, 6))?.name,
        'Lunedì dell’Angelo',
      );
    });

    test('Pasqua 2025 e 2027', () {
      expect(ItalianNationalHolidays.easterSunday(2025), DateTime(2025, 4, 20));
      expect(ItalianNationalHolidays.easterSunday(2027), DateTime(2027, 3, 28));
    });

    test('giorno feriale non è festività', () {
      expect(ItalianNationalHolidays.on(DateTime(2026, 3, 10)), isNull);
    });

    test('LocalHolidayOverrides default vuoto', () {
      expect(LocalHolidayOverrides.entries, isEmpty);
    });

    test('forYear conta 12 festività nazionali', () {
      expect(ItalianNationalHolidays.forYear(2026), hasLength(12));
    });
  });
}
