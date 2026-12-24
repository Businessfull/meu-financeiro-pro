import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import '../lib/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('captura visual das cinco telas principais', (tester) async {
    app.main();
    await binding.convertFlutterSurfaceToImage();

    // Aguarda a inicialização real do banco criptografado e a renderização do app.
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

    const tabs = <String, String>{
      'Lançamentos': '02-lancamentos',
      'Metas': '03-metas',
      'Análises': '04-analises',
      'Ajustes': '05-ajustes',
    };

    for (final entry in tabs.entries) {
      final tab = find.text(entry.key).last;
      await tester.ensureVisible(tab);
      await tester.tap(tab);
      await tester.pumpAndSettle();
      await binding.takeScreenshot(entry.value);
    }

    // Confirma que as cinco áreas foram efetivamente exibidas.
    expect(find.text('Lançamentos'), findsWidgets);
    expect(find.text('Metas financeiras'), findsOneWidget);
    expect(find.text('Análises'), findsOneWidget);
    expect(find.text('Ajustes'), findsOneWidget);
  });
}
