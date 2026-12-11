import 'package:flutter/material.dart';

import '../data/library.dart';
import '../ui/furigana.dart';
import '../ui/page.dart';
import '../ui/tokens.dart';

const _levels = ['All', 'N5', 'N4', 'N3', 'N2', 'N1'];

/// Every grammar pattern in the offline library, filterable and searchable.
class GrammarLibraryScreen extends StatefulWidget {
  const GrammarLibraryScreen({super.key});

  @override
  State<GrammarLibraryScreen> createState() => _GrammarLibraryScreenState();
}

class _GrammarLibraryScreenState extends State<GrammarLibraryScreen> {
  Library? _library;
  String _level = 'All';
  String _query = '';

  @override
  void initState() {
    super.initState();
    Library.load().then((library) {
      if (mounted) setState(() => _library = library);
    });
  }

  List<GrammarPattern> get _visible {
    final library = _library;
    if (library == null) return const [];
    var patterns = library.patternsAt(_level == 'All' ? null : _level);
    final query = _query.trim().toLowerCase();
    if (query.isNotEmpty) {
      patterns = patterns
          .where((p) =>
              p.pattern.contains(query) ||
              p.meaning.toLowerCase().contains(query) ||
              p.romaji.toLowerCase().contains(query))
          .toList(growable: false);
    }
    return patterns;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final patterns = _visible;
    return KoePage(
      eyebrow: 'GRAMMAR LIBRARY',
      purpose: 'Every pattern, every construction, in one place.',
      onEnd: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final level in _levels)
                Padding(
                  padding: const EdgeInsets.only(right: KoeSpace.s8),
                  child: ChoiceChip(
                    label: Text(level),
                    selected: _level == level,
                    onSelected: (_) => setState(() => _level = level),
                  ),
                ),
            ],
          ),
          const SizedBox(height: KoeSpace.s8),
          TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search the pattern or its meaning',
              prefixIcon: const Icon(Icons.search, size: 20),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(KoeRadius.field),
              ),
            ),
          ),
          const SizedBox(height: KoeSpace.s8),
          Text(
            '${patterns.length} patterns · ${_library == null ? '…' : '${_library!.patterns.fold<int>(0, (n, p) => n + p.examples.length)} example sentences'}',
            style: KoeType.label(scheme.onSurfaceVariant),
          ),
          const SizedBox(height: KoeSpace.s8),
          Expanded(
            child: _library == null
                ? const Center(child: CircularProgressIndicator())
                : ListView.separated(
                    itemCount: patterns.length,
                    separatorBuilder: (_, _) => const SizedBox(height: KoeSpace.s8),
                    itemBuilder: (context, i) {
                      final pattern = patterns[i];
                      return InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => GrammarPatternScreen(pattern: pattern),
                          ),
                        ),
                        borderRadius: BorderRadius.circular(KoeRadius.card),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: KoeSpace.s16, vertical: KoeSpace.s12),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 36,
                                child: Text(pattern.level,
                                    style: KoeType.label(scheme.onSurfaceVariant)),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(pattern.pattern,
                                        style: KoeType.title.copyWith(fontSize: 19)),
                                    const SizedBox(height: 2),
                                    Text(pattern.meaning,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: KoeType.body
                                            .copyWith(color: scheme.onSurfaceVariant)),
                                  ],
                                ),
                              ),
                              Text('${pattern.examples.length}',
                                  style: KoeType.number.copyWith(
                                      fontSize: 13, color: scheme.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// One pattern: what it means, how it is built, and real constructions.
class GrammarPatternScreen extends StatelessWidget {
  const GrammarPatternScreen({super.key, required this.pattern});

  final GrammarPattern pattern;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return KoePage(
      eyebrow: 'PATTERN · ${pattern.level}',
      purpose: 'Read the construction, then the sentences.',
      onEnd: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(pattern.pattern, style: KoeType.display.copyWith(fontSize: 40)),
          const SizedBox(height: KoeSpace.s4),
          Text(
            [pattern.romaji, pattern.meaning].where((s) => s.isNotEmpty).join('  ·  '),
            style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: KoeSpace.s16),
          if (pattern.formation.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(KoeSpace.s12),
              decoration: koeSurface(scheme.primaryContainer,
                  scheme.primary.withValues(alpha: 0.25)),
              child: Text(
                'How it is built: ${pattern.formation}',
                style: KoeType.body.copyWith(color: scheme.onPrimaryContainer),
              ),
            ),
          if (pattern.notes.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s12),
            Text(pattern.notes, style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
          ],
          const SizedBox(height: KoeSpace.s24),
          Text('Constructions', style: KoeType.label(scheme.onSurfaceVariant)),
          const SizedBox(height: KoeSpace.s8),
          for (final example in pattern.examples)
            Padding(
              padding: const EdgeInsets.only(bottom: KoeSpace.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FuriganaText(
                    example.furigana.isNotEmpty ? example.furigana : example.japanese,
                    style: KoeType.body.copyWith(fontSize: 18, height: 1.6),
                  ),
                  if (example.english.isNotEmpty) ...[
                    const SizedBox(height: KoeSpace.s4),
                    Text(example.english,
                        style: KoeType.body.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
          if (pattern.tags.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s8),
            Wrap(
              spacing: KoeSpace.s8,
              children: [
                for (final tag in pattern.tags)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(tag, style: KoeType.label(scheme.onSurfaceVariant)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
