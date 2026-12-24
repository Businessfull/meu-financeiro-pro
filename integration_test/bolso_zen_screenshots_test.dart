import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
      reason: 'A tela inicial não está selecionada ao abrir o app.',
    );
    await binding.takeScreenshot('01-inicio');

    const tabs = <String, int>{
      'Lançamentos': 1,
      'Metas': 2,
      'Análises': 3,
      'Ajustes': 4,
    };
    const screenshots = <String, String>{
      'Lançamentos': '02-lancamentos',
      'Metas': '03-metas',
      'Análises': '04-analises',
      'Ajustes': '05-ajustes',
    };

    for (final entry in tabs.entries) {
      final destination = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(entry.key),
      );
      expect(destination, findsOneWidget,
          reason: 'A aba ${entry.key} não está disponível na navegação.');
      await tester.tap(destination);
      await tester.pumpAndSettle();

      final navigation = tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      );
      expect(navigation.selectedIndex, entry.value,
          reason: 'A navegação não selecionou a aba ${entry.key}.');

      final stack = tester.widget<IndexedStack>(find.byType(IndexedStack));
      expect(stack.index, entry.value,
          reason: 'O conteúdo da tela ${entry.key} não foi ativado.');

      await binding.takeScreenshot(screenshots[entry.key]!);
    }
  });
}
