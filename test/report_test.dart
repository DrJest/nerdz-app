import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/widgets/report_dialog.dart';
import 'package:provider/provider.dart';

class _FakeApi extends NerdzApi {
  final reports = <Map<String, Object>>[];

  @override
  Future<void> report({
    required String kind,
    required int target,
    required String reason,
    bool project = false,
    String note = '',
  }) async {
    reports.add({'kind': kind, 'target': target, 'reason': reason, 'project': project, 'note': note});
  }
}

void main() {
  testWidgets('the report dialog sends the reason and the note', (tester) async {
    final api = _FakeApi();
    await tester.pumpWidget(
      Provider<NerdzApi>.value(
        value: api,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    reportContent(context, kind: 'comment', target: 7, project: true, what: 'this comment'),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Report this comment'), findsOneWidget);

    // no reason, no report
    await tester.tap(find.widgetWithText(FilledButton, 'Report'));
    await tester.pumpAndSettle();
    expect(api.reports, isEmpty);

    await tester.tap(find.text(reportReasons['child_safety']!));
    await tester.pumpAndSettle();
    expect(find.textContaining("Don't copy, save or share"), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  in the second reply  ');
    await tester.tap(find.widgetWithText(FilledButton, 'Report'));
    await tester.pumpAndSettle();

    expect(api.reports, [
      {'kind': 'comment', 'target': 7, 'reason': 'child_safety', 'project': true, 'note': 'in the second reply'},
    ]);
    expect(find.text('Report this comment'), findsNothing);
    expect(find.textContaining('the administrators received your report'), findsOneWidget);
  });
}
