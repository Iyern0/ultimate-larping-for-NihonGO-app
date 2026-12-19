import 'dart:async';

import 'package:flutter/material.dart';

import '../data/dictionary_db.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';
import '../ui/word_detail_sheet.dart';
import '../widgets.dart';

/// Offline Takoboto-style dictionary lookup supporting romaji (`taberu`),
/// English (`eat`), kana, and kanji with radicals and example phrases.
class DictionaryScreen extends StatefulWidget {
  const DictionaryScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  String? _error;
  List<DictKanji> _kanji = const [];
  List<DictWord> _words = const [];

  @override
  void initState() {
    super.initState();
    final initial = widget.initialQuery?.trim();
    if (initial != null && initial.isNotEmpty) {
      _controller.text = initial;
      _runSearch(initial);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 160), () {
      _runSearch(value);
    });
  }

  Future<void> _runSearch(String raw) async {
    final q = raw.trim();
    if (q.isEmpty) {
      setState(() {
        _kanji = const [];
        _words = const [];
        _searching = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final dict = DictionaryDatabase.instance;
      final kanji = await dict.searchKanji(q, limit: 10);
      final words = await dict.searchWords(q, limit: 35);
      if (!mounted) return;
      setState(() {
        _kanji = kanji;
        _words = words;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = 'Dictionary could not be opened: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = _controller.text.trim();

    return KoePage(
      eyebrow: 'OFFLINE DICTIONARY',
      purpose: 'Search in romaji, English, kana, or kanji — 100% offline.',
      onEnd: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            onSubmitted: _runSearch,
            decoration: InputDecoration(
              hintText: 'Try "taberu", "eat", "食べる", or "やくそく"',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _controller.clear();
                        _runSearch('');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
          const SizedBox(height: KoeSpace.s16),
          if (_searching)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: KoeSpace.s24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_error != null)
            EmptyNote(
              icon: Icons.error_outline,
              title: 'Dictionary unavailable',
              body: _error!,
            )
          else if (query.isEmpty) ...[
            const EmptyNote(
              icon: Icons.menu_book_outlined,
              title: 'Instant romaji & kanji lookup',
              body:
                  'Type any Japanese word in abc romaji (like "taberu" or "yakusoku"), English meaning, or kanji. Tap any result for radicals, example sentences, and kanji tracking.',
            ),
            const SizedBox(height: KoeSpace.s16),
            Wrap(
              spacing: KoeSpace.s8,
              runSpacing: KoeSpace.s8,
              children: [
                for (final sample in const ['taberu', 'yakusoku', 'muri', 'promise', '駅'])
                  ActionChip(
                    label: Text(sample),
                    onPressed: () {
                      _controller.text = sample;
                      _runSearch(sample);
                    },
                  ),
              ],
            ),
          ] else if (_kanji.isEmpty && _words.isEmpty) ...[
            EmptyNote(
              icon: Icons.search_off_rounded,
              title: 'No matches for "$query"',
              body: 'Try a simpler root form, English word, or hiragana reading.',
            ),
          ] else ...[
            if (_kanji.isNotEmpty) ...[
              SectionLabel('Kanji matches (${_kanji.length})'),
              SizedBox(
                height: 74,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _kanji.length,
                  separatorBuilder: (_, _) => const SizedBox(width: KoeSpace.s8),
                  itemBuilder: (context, i) {
                    final k = _kanji[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(KoeRadius.field),
                      onTap: () => showWordDetailSheet(context, kanjiChar: k.char),
                      child: Container(
                        width: 68,
                        padding: const EdgeInsets.all(KoeSpace.s8),
                        decoration: koeSurface(
                          scheme.surfaceContainerLow,
                          scheme.outline,
                          radius: KoeRadius.field,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              k.char,
                              style: KoeType.title.copyWith(fontSize: 22),
                            ),
                            Text(
                              'N${k.jlpt}',
                              style: KoeType.label(scheme.primary),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: KoeSpace.s24),
            ],
            if (_words.isNotEmpty) ...[
              SectionLabel('Words (${_words.length})'),
              for (final w in _words)
                Padding(
                  padding: const EdgeInsets.only(bottom: KoeSpace.s8),
                  child: Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(KoeRadius.field),
                      side: BorderSide(color: scheme.outline),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(KoeRadius.field),
                      onTap: () => showWordDetailSheet(context, word: w),
                      child: Padding(
                        padding: const EdgeInsets.all(KoeSpace.s16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          w.headword,
                                          style: KoeType.title
                                              .copyWith(fontSize: 20),
                                        ),
                                      ),
                                      const SizedBox(width: KoeSpace.s8),
                                      Text(
                                        w.reading,
                                        style: KoeType.body.copyWith(
                                          fontSize: 13,
                                          color: scheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    w.romaji,
                                    style: KoeType.number.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: KoeSpace.s4),
                                  Text(
                                    w.gloss,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: KoeType.body.copyWith(
                                      fontSize: 13,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (w.jlpt != null || w.pitch != null) ...[
                              const SizedBox(width: KoeSpace.s8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (w.jlpt != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: koeSurface(
                                        scheme.surfaceContainerHighest,
                                        scheme.outline,
                                        radius: KoeRadius.chip,
                                      ),
                                      child: Text(
                                        'N${w.jlpt}',
                                        style: KoeType.label(scheme.primary),
                                      ),
                                    ),
                                  if (w.pitch != null) ...[
                                    if (w.jlpt != null)
                                      const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: koeSurface(
                                        scheme.primary.withValues(alpha: 0.14),
                                        scheme.primary.withValues(alpha: 0.4),
                                        radius: KoeRadius.chip,
                                      ),
                                      child: Text(
                                        '[${w.pitch}]',
                                        style: KoeType.label(scheme.primary),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
