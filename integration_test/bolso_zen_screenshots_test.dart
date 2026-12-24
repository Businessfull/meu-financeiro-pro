import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:integration_test/integration_test.dart';
import 'package:meu_financeiro/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('captura visual das cinco telas principais', (tester) async {
    app.main();
    await binding.convertFlutterSurfaceToImage();

    var dashboardReady = false;
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (find.text('BEM-VINDO AO BOLSO ZEN').evaluate().isNotEmpty) {
        dashboardReady = true;
        break;
      }
    }
    expect(dashboardReady, isTrue,
        reason: 'O dashboard não carregou no emulador Android.');

    await tester.pumpAndSettle();
    await binding.takeScreenshot('01-inicio');

    const screens = <String, String>{
      'Lançamentos': 'Lançamentos',
      'Metas': 'Metas financeiras',
      'Análises': 'Análises',
      'Ajustes': 'Ajustes',
    };
    const screenshots = <String, String>{
      'Lançamentos': '02-lancamentos',
      'Metas': '03-metas',
      'Análises': '04-analises',
      'Ajustes': '05-ajustes',
    };

    for (final entry in screens.entries) {
      final destination = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(entry.key),
      );
      expect(destination, findsOneWidget,
          reason: 'A aba ${entry.key} não está disponível na navegação.');
      await tester.tap(destination);
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget,
          reason: 'A tela ${entry.value} não foi exibida após a navegação.');
      await binding.takeScreenshot(screenshots[entry.key]!);
    }
  });
}
