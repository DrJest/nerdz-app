import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/page_spec.dart';

void main() {
  testWidgets('a page is not opened on top of itself: back leads to the page before', (tester) async {
    await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const Text('home')));
    final context = navigatorKey.currentContext!;
    final name = postPageName(BoardType.user, 'Tester', 5);

    unawaited(push<void>(context, const Text('post'), name: name));
    await tester.pumpAndSettle();
    // the same notification tapped again, or the post by another reference: no copy
    unawaited(push<void>(context, const Text('post again'), name: postPageName(BoardType.user, 'tester', 5)));
    await tester.pumpAndSettle();
    expect(find.text('post again'), findsNothing);

    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);

    // another post is a page of its own
    unawaited(push<void>(context, const Text('post'), name: name));
    await tester.pumpAndSettle();
    unawaited(push<void>(context, const Text('other post'), name: postPageName(BoardType.user, 'tester', 6)));
    await tester.pumpAndSettle();
    expect(find.text('other post'), findsOneWidget);
  });

  testWidgets('links of other schemes than the web and mail are not opened', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('home')),
      ),
    );
    final context = navigatorKey.currentContext!;
    for (final url in ['otherapp://do?x=1', 'intent://scan/#Intent;scheme=zxing;end', 'file:///etc/passwd']) {
      await openUrl(context, url);
      await tester.pump();
      expect(find.text('Cannot open $url'), findsOneWidget, reason: url);
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      await tester.pumpAndSettle();
    }
  });
}
