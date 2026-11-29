import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/backoffice/practice_registry_admin.dart';

void main() {
  group('parsePracticeRegistryProgressiveInput', () {
    test('1 → 2025/00001', () {
      final p = parsePracticeRegistryProgressiveInput('1', selectedYear: 2025);
      expect(p.isValid, isTrue);
      expect(p.number, 1);
      expect(
        formatPracticeRegistryCode(year: 2025, number: p.number!),
        '2025/00001',
      );
    });

    test('25 → 2025/00025', () {
      final p = parsePracticeRegistryProgressiveInput('25', selectedYear: 2025);
      expect(p.number, 25);
      expect(
        formatPracticeRegistryCode(year: 2025, number: p.number!),
        '2025/00025',
      );
    });

    test('125 → 2025/00125', () {
      final p = parsePracticeRegistryProgressiveInput('125', selectedYear: 2025);
      expect(p.number, 125);
      expect(
        formatPracticeRegistryCode(year: 2025, number: p.number!),
        '2025/00125',
      );
    });

    test('cambio anno aggiorna anteprima', () {
      final p = parsePracticeRegistryProgressiveInput('150', selectedYear: 2026);
      expect(
        formatPracticeRegistryCode(year: 2026, number: p.number!),
        '2026/00150',
      );
    });

    test('input non numerico rifiutato', () {
      final p = parsePracticeRegistryProgressiveInput(
        'abc',
        selectedYear: 2025,
      );
      expect(p.isValid, isFalse);
      expect(p.errorMessage, isNotNull);
    });

    test('zero e negativi rifiutati', () {
      expect(
        parsePracticeRegistryProgressiveInput('0', selectedYear: 2025).isValid,
        isFalse,
      );
      expect(
        parsePracticeRegistryProgressiveInput('-3', selectedYear: 2025).isValid,
        isFalse,
      );
    });

    test('maggiore di 99999 rifiutato', () {
      final p = parsePracticeRegistryProgressiveInput(
        '100000',
        selectedYear: 2025,
      );
      expect(p.isValid, isFalse);
      expect(p.errorMessage, contains('99999'));
    });

    test('incolla 2025/00001 con anno coincidente → progressivo 1', () {
      final p = parsePracticeRegistryProgressiveInput(
        '2025/00001',
        selectedYear: 2025,
      );
      expect(p.isValid, isTrue);
      expect(p.number, 1);
      expect(p.fromPastedFullCode, isTrue);
      expect(p.normalizedProgressiveText, '1');
    });

    test('incolla con anno diverso → errore esplicito, nessun cambio silenzioso',
        () {
      final p = parsePracticeRegistryProgressiveInput(
        '2024/00001',
        selectedYear: 2025,
      );
      expect(p.isValid, isFalse);
      expect(p.number, isNull);
      expect(p.errorMessage, contains('non coincide'));
      expect(p.errorMessage, contains('2024'));
      expect(p.errorMessage, contains('2025'));
    });

    test('barra senza formato completo → guida al progressivo', () {
      final p = parsePracticeRegistryProgressiveInput(
        '2025/',
        selectedYear: 2025,
      );
      expect(p.isValid, isFalse);
      expect(p.errorMessage, contains('solo il progressivo'));
    });
  });
}
