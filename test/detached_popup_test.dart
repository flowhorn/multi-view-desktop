import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiview_desktop/multiview_desktop.dart';

void main() {
  test('invalid geometry fails before allocating a native popup', () async {
    for (final size in [Size.zero, Size.infinite, const Size(double.nan, 40)]) {
      await expectLater(DetachedPopup.create(size: size), throwsArgumentError);
    }
    const size = Size(160, 40);
    await expectLater(
      DetachedPopup.create(size: size, inset: -1),
      throwsArgumentError,
    );
    await expectLater(
      DetachedPopup.create(size: size, cornerRadius: double.nan),
      throwsArgumentError,
    );
  });
}
