import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/school_pc_collaudo_gate.dart';

void main() {
  test('default build: collaudo OFF (pairing abbandonato)', () {
    expect(SchoolPcCollaudoGate.collaudoBuildFlag, isFalse);
    expect(SchoolPcCollaudoGate.adminOpsEnabled, isFalse);
    expect(
      SchoolPcCollaudoGate.kioskUiAllowed(hasLocalProof: true),
      isFalse,
    );
    expect(SchoolPcCollaudoGate.featureEnabled, isFalse);
    expect(SchoolPcCollaudoGate.adminUiVisible, isFalse);
  });

  test('kiosk richiede proof anche se admin fosse on (contratto)', () {
    // Senza define collaudo, proof sola non basta.
    expect(
      SchoolPcCollaudoGate.kioskUiAllowed(hasLocalProof: false),
      isFalse,
    );
  });

  test('ref staging/prod documentati e distinti', () {
    expect(SchoolPcCollaudoGate.stagingProjectRef, 'bpnwxkhtyirivspbyabt');
    expect(SchoolPcCollaudoGate.productionProjectRef, 'pklzvgpflvvuucdpzsga');
    expect(
      SchoolPcCollaudoGate.stagingProjectRef,
      isNot(SchoolPcCollaudoGate.productionProjectRef),
    );
  });
}
