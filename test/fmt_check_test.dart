import 'package:flutter_test/flutter_test.dart';
import 'package:mizaniyati/utils.dart';
void main() {
  test('money format', () {
    print('[${money(8500)}] [${money(5455.5)}] [${money(394.5)}] [${money(2000)}]');
  });
}
