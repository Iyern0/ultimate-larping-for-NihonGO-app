/// Plain data handed from the `.apkg` parser to the database. Kept free of
/// Flutter and SQLite imports so both sides can depend on it without a cycle.
class AnkiImportCard {
  const AnkiImportCard({
    required this.ordinal,
    required this.front,
    required this.back,
    this.simplified = false,
  });

  /// Template ordinal that produced this card.
  final int ordinal;

  /// Koe text markup, already rendered.
  final String front;

  /// Koe text markup, already rendered.
  final String back;

  /// True when the note type used a construct this renderer does not support,
  /// so the card is a faithful-but-partial version of the original.
  final bool simplified;
}

class AnkiImportNote {
  const AnkiImportNote({
    this.guid,
    required this.fields,
    this.tags,
    required this.cards,
  });

  final String? guid;

  /// Raw field values in note-type order.
  final List<String> fields;
  final String? tags;
  final List<AnkiImportCard> cards;
}

/// One deck's worth of parsed material, ready to be written.
class AnkiImportDeck {
  const AnkiImportDeck({
    required this.name,
    this.sourceFile,
    required this.notes,
  });

  final String name;
  final String? sourceFile;
  final List<AnkiImportNote> notes;

  int get cardCount => notes.fold(0, (sum, n) => sum + n.cards.length);
}
