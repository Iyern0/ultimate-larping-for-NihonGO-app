import 'package:flutter_test/flutter_test.dart';
import 'package:koe/data/library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the shipped library parses with every pattern and word', () async {
    final library = await Library.load();

    expect(library.patterns.length, 526);
    expect(library.words.length, 7811);

    expect(library.patterns.every((p) => p.pattern.isNotEmpty), isTrue);
    expect(library.patterns.every((p) => p.meaning.isNotEmpty), isTrue);
    expect(library.patterns.every((p) => p.formation.isNotEmpty), isTrue);
    expect(library.patterns.every((p) => p.examples.isNotEmpty), isTrue);
    expect(library.words.every((w) => w.word.isNotEmpty), isTrue);
    expect(library.words.every((w) => w.reading.isNotEmpty), isTrue);
    expect(library.words.every((w) => w.meanings.isNotEmpty), isTrue);

    final examples = library.patterns.fold<int>(0, (n, p) => n + p.examples.length);
    expect(examples, greaterThan(2000));
  });
}
