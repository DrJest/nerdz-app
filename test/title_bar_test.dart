import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/ui/composer_page.dart';
import 'package:nerdz/ui/settings_page.dart';
import 'package:nerdz/widgets/restart_bar.dart';
import 'package:nerdz/widgets/title_bar.dart';
import 'package:provider/provider.dart';

void main() {
  Future<List<MethodCall>> open(WidgetTester tester) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('eu.nerdz.app/window'), (
      c,
    ) async {
      calls.add(c);
      return c.method == 'getSystemTitleBar' ? true : null;
    });
    final api = NerdzApi();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppState(api)),
          ChangeNotifierProvider(create: (_) => NotificationCenter(api)),
        ],
        child: MaterialApp(
          theme: buildTheme(Brightness.dark),
          navigatorKey: navigatorKey,
          builder: (_, child) => TitleBarTheme(child: RestartBar(child: child!)),
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return calls;
  }

  testWidgets('on Linux the title bar follows the theme and can be the one of the system', (tester) async {
    final calls = await open(tester);
    expect(calls.firstWhere((c) => c.method == 'setDark').arguments, true);
    final tile = find.widgetWithText(SwitchListTile, 'System title bar');
    expect(tester.widget<SwitchListTile>(tile).value, true);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(calls.last.method, 'setSystemTitleBar');
    expect(calls.last.arguments, false);
    expect(tester.widget<SwitchListTile>(tile).value, false);

    // the bar stays, on every page, until the restart
    const notice = 'Restart the app to apply the new settings';
    expect(find.text(notice), findsOneWidget);
    final text = TextEditingController(text: 'a draft');
    addTearDown(text.dispose);
    final context = tester.element(find.byType(SettingsPage));
    final composer = ComposerPage.inline(draft: text, onPosted: (_) {});
    unawaited(push<void>(context, Scaffold(body: composer)));
    await tester.pumpAndSettle();
    expect(find.text(notice), findsOneWidget);
    // it asks before losing what is being written
    await tester.tap(find.text('Restart'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'restart'), isEmpty);
    text.clear();
    await tester.tap(find.text('Restart'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'restart'), hasLength(1));

    // back to the setting in use: nothing to apply
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text(notice), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('elsewhere there is no title bar to set', (tester) async {
    final calls = await open(tester);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('System title bar'), findsNothing);
    expect(calls, isEmpty);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));

  testWidgets('the phones never show the restart bar', (tester) async {
    await open(tester);
    restartNotice.changed('test', from: 1, to: 2);
    await tester.pumpAndSettle();
    expect(find.text('Restart'), findsNothing);
    restartNotice.changed('test', from: 2, to: 1);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));
}
