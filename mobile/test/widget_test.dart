import 'package:flutter_test/flutter_test.dart';
import 'package:smart_farm_8266/theme/app_theme.dart';

void main() {
  test('app theme builds', () {
    final theme = buildAppTheme();
    expect(theme.useMaterial3, isTrue);
  });
}
