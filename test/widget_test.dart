import 'package:flutter_test/flutter_test.dart';
import 'package:meu_financeiro/main.dart';

void main() {
  test('formatação de moeda brasileira', () {
    expect(brl.format(1234.5), contains('1.234,50'));
  });
}
