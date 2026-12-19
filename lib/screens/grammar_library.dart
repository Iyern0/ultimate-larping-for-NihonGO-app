import 'package:flutter/material.dart';

import '../data/library.dart';
import '../services/tts.dart';
import '../ui/page.dart';
import '../ui/tappable_jp_text.dart';
import '../ui/tokens.dart';
import '../widgets.dart';

const _levels = ['All', 'N5', 'N4', 'N3', 'N2', 'N1'];

/// Every grammar pattern in the offline library, filterable and searchable.
class GrammarLibraryScreen extends StatefulWidget {
  const GrammarLibraryScreen({super.key});

  @override
  State<GrammarLibraryScreen> createState() => _GrammarLibraryScreenState();
}

class _GrammarLibraryScreenState extends State<GrammarLibraryScreen> {
  Library? _library;
  String? _error;
  String _level = 'All';
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final library = await Library.load();
      if (!mounted) return;
      setState(() => _library = library);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  List<GrammarPattern> get _visible {
    final library = _library;
    if (library == null) return const [];
    var patterns = library.patternsAt(_level == 'All' ? null : _level);
    final query = _query.trim().toLowerCase();
    if (query.isNotEmpty) {
      patterns = patterns
          .where(
            (p) =>
                p.pattern.contains(query) ||
                p.meaning.toLowerCase().contains(query) ||
                p.romaji.toLowerCase().contains(query),
          )
          .toList(growable: false);
    }
    return patterns;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final patterns = _visible;

    return KoePage(
      eyebrow: 'GRAMMAR LIBRARY',
      jpMark: '典',
      purpose: 'Every pattern, every construction, in one place.',
      scroll: false,
      onEnd: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _levels.length,
              separatorBuilder: (_, _) => const SizedBox(width: KoeSpace.s8),
              itemBuilder: (context, i) {
                final level = _levels[i];
                return ChoiceChip(
                  label: Text(level),
                  selected: _level == level,
                  onSelected: (_) => setState(() => _level = level),
                );
              },
            ),
          ),
          const SizedBox(height: KoeSpace.s8),
          TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'Search the pattern or its meaning',
              prefixIcon: Icon(Icons.search_rounded, size: 20),
            ),
          ),
          const SizedBox(height: KoeSpace.s8),
          Text(
            _library == null
                ? 'Loading library…'
                : '${patterns.length} patterns · ${_library!.patterns.fold<int>(0, (n, p) => n + p.examples.length)} examples',
            style: KoeType.label(scheme.onSurfaceVariant),
          ),
          const SizedBox(height: KoeSpace.s8),
          Expanded(
            child: _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        EmptyNote(
                          icon: Icons.error_outline,
                          title: 'Could not load pattern library',
                          body: _error!,
                        ),
                        const SizedBox(height: KoeSpace.s12),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                : _library == null
                    ? const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : ListView.separated(
                        itemCount: patterns.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: KoeSpace.s8),
                        itemBuilder: (context, i) {
                          final pattern = patterns[i];
                          return Container(
                            decoration: koeElevatedSurface(
                              brightness,
                              scheme.surfaceContainerLow,
                              scheme.outline,
                              radius: KoeRadius.field,
                            ),
                            child: InkWell(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      GrammarPatternScreen(pattern: pattern),
                                ),
                              ),
                              borderRadius:
                                  BorderRadius.circular(KoeRadius.field),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: KoeSpace.s16,
                                  vertical: KoeSpace.s12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: koeSurface(
                                        scheme.primary.withValues(alpha: 0.12),
                                        Colors.transparent,
                                        radius: 8,
                                      ),
                                      child: Text(
                                        pattern.level,
                                        style: KoeType.label(scheme.primary),
                                      ),
                                    ),
                                    const SizedBox(width: KoeSpace.s12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            pattern.pattern,
                                            style: KoeType.title
                                                .copyWith(fontSize: 18),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            pattern.meaning,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: KoeType.body.copyWith(
                                              fontSize: 13,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: KoeSpace.s8),
                                    Text(
                                      '${pattern.examples.length}',
                                      style: KoeType.number.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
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
    final brightness = Theme.of(context).brightness;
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
            [pattern.romaji, pattern.meaning]
                .where((s) => s.isNotEmpty)
                .join('  ·  '),
            style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: KoeSpace.s16),
          if (pattern.formation.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(KoeSpace.s16),
              decoration: koeHeroSurface(brightness, scheme),
              child: Text(
                'How it is built: ${pattern.formation}',
                style: KoeType.body.copyWith(color: scheme.onSurface),
              ),
            ),
          if (pattern.notes.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s12),
            Text(
              pattern.notes,
              style: KoeType.body.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: KoeSpace.s24),
          Text('CONSTRUCTIONS', style: KoeType.label(scheme.onSurfaceVariant)),
          const SizedBox(height: KoeSpace.s8),
          for (final example in pattern.examples)
            Container(
              margin: const EdgeInsets.only(bottom: KoeSpace.s12),
              padding: const EdgeInsets.all(KoeSpace.s16),
              decoration: koeElevatedSurface(
                brightness,
                scheme.surfaceContainerLow,
                scheme.outline,
                radius: KoeRadius.field,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TappableJpText(
                          example.furigana.isNotEmpty
                              ? example.furigana
                              : example.japanese,
                          style: KoeType.body.copyWith(fontSize: 18, height: 1.6),
                        ),
                        if (example.english.isNotEmpty) ...[
                          const SizedBox(height: KoeSpace.s4),
                          Text(
                            example.english,
                            style: KoeType.body.copyWith(
                              fontSize: 13,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Listen',
                    onPressed: () => TtsService.instance.speak(example.japanese),
                    icon: const Icon(Icons.volume_up_rounded, size: 20),
                    color: scheme.primary,
                  ),
                ],
              ),
            ),
          if (pattern.tags.isNotEmpty) ...[
            const SizedBox(height: KoeSpace.s8),
            Wrap(
              spacing: KoeSpace.s8,
              runSpacing: KoeSpace.s8,
              children: [
                for (final tag in pattern.tags)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      tag,
                      style: KoeType.label(scheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
