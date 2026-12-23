import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/theme.dart';

void main() {
  tearDown(installedFonts.clear);

  testWidgets('on Linux the emojis come right after the first font installed', (tester) async {
    await tester.pump();
    List<String?> fonts(TextStyle style) => [style.fontFamily, ...?style.fontFamilyFallback].take(2).toList();
    TextStyle text() => buildTheme(Brightness.dark).textTheme.bodyMedium!;
    expect(fonts(text()), ['Roboto', 'Noto Color Emoji']);
    installedFonts.addAll(['Arial', 'DejaVu Sans', 'Hack']);
    expect(fonts(text()), ['Arial', 'Noto Color Emoji']);
    expect(fonts(monospace), ['Hack', 'Noto Color Emoji']);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('the fonts of the phones are their own', (tester) async {
    await tester.pump();
    expect(buildTheme(Brightness.dark).textTheme.bodyMedium!.fontFamilyFallback, isNull);
    expect(monospace.fontFamily, 'monospace');
    expect(monospace.fontFamilyFallback, isNull);
  }, variant: TargetPlatformVariant.mobile());
}
