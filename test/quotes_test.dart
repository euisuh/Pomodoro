import 'package:flutter_test/flutter_test.dart';
import 'package:pomodoro/data/provider/api_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("bundled quotes load and have text", () async {
    final quotes = await ApiService.getWorkHardQuote();
    expect(quotes, isNotEmpty);
    expect(quotes.every((q) => q.quote.isNotEmpty), isTrue);
  });
}
