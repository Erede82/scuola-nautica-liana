import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/utils/ios_pwa_safe_padding.dart';

void main() {
  test('applica inset solo se web+iOS+standalone e top troppo basso', () {
    expect(
      LianaIosPwaSafePadding.shouldApply(
        isWeb: true,
        isIosWeb: true,
        isStandalone: true,
        paddingTop: 0,
      ),
      isTrue,
    );
    expect(
      LianaIosPwaSafePadding.shouldApply(
        isWeb: true,
        isIosWeb: true,
        isStandalone: true,
        paddingTop: 47,
      ),
      isFalse,
    );
    expect(
      LianaIosPwaSafePadding.shouldApply(
        isWeb: true,
        isIosWeb: true,
        isStandalone: false,
        paddingTop: 0,
      ),
      isFalse,
      reason: 'Safari tab non standalone',
    );
    expect(
      LianaIosPwaSafePadding.shouldApply(
        isWeb: false,
        isIosWeb: true,
        isStandalone: true,
        paddingTop: 0,
      ),
      isFalse,
    );
  });

  test('apply su stub non-web lascia i dati invariati', () {
    const data = MediaQueryData(size: Size(390, 844));
    final out = LianaIosPwaSafePadding.apply(data);
    expect(out.padding.top, data.padding.top);
  });
}
