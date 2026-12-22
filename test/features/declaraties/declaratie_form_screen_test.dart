import 'package:engine_energy_app/features/declaraties/screens/declaratie_form_screen.dart';
import 'package:engine_energy_app/features/planning/data/test_bon.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(WidgetTester tester) async {
    // Breedte van een gewone iPhone.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      CupertinoApp(home: DeclaratieFormScreen(order: TestBon.order())),
    );
  }

  bool gekozen(WidgetTester tester, String label) => tester
      .widgetList<Semantics>(
        find.ancestor(of: find.text(label), matching: find.byType(Semantics)),
      )
      .any((s) => s.properties.checked == true);

  testWidgets('beide creditcards zijn los van elkaar te kiezen', (tester) async {
    await open(tester);
    expect(find.text('Creditcard'), findsNothing);
    expect(gekozen(tester, 'Betaalpas EE'), isTrue);

    for (final label in ['Creditcard Wim', 'Creditcard Robert']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(gekozen(tester, label), isTrue);
    }
    expect(gekozen(tester, 'Creditcard Wim'), isFalse);
    expect(gekozen(tester, 'Betaalpas EE'), isFalse);
  });
}
