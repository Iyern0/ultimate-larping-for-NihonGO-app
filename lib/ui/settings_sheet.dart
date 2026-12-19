import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/database.dart';
import '../services/tts.dart';
import '../theme.dart';
import 'tokens.dart';

/// Opens the mobile-first Calm Settings sheet backed by [AppDatabase].
Future<void> showKoeSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _KoeSettingsSheet(),
  );
}

class _KoeSettingsSheet extends StatefulWidget {
  const _KoeSettingsSheet();

  @override
  State<_KoeSettingsSheet> createState() => _KoeSettingsSheetState();
}

class _KoeSettingsSheetState extends State<_KoeSettingsSheet> {
  bool _loading = true;
  double _retention = 0.90;
  int _newPerDay = 10;
  double _ttsRate = 0.9;
  bool _autoPlay = true;
  bool _showRomaji = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = AppDatabase.instance;
    try {
      final retention = await db.getDoubleSetting(
        'fsrs_retention_target',
        defaultValue: 0.90,
      );
      final newPerDay = await db.getIntSetting(
        'fsrs_new_per_day',
        defaultValue: 10,
      );
      final ttsRate = await db.getDoubleSetting(
        'tts_rate',
        defaultValue: 0.9,
      );
      final autoPlay = await db.getBoolSetting(
        'anki_autoplay',
        defaultValue: true,
      );
      final showRomaji = await db.getBoolSetting(
        'speak_romaji',
        defaultValue: true,
      );
      if (!mounted) return;
      setState(() {
        _retention = retention;
        _newPerDay = newPerDay;
        _ttsRate = ttsRate;
        _autoPlay = autoPlay;
        _showRomaji = showRomaji;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        KoeSpace.s24,
        KoeSpace.s16,
        KoeSpace.s24,
        KoeSpace.s24,
      ),
      child: _loading
          ? const SizedBox(
              height: 180,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: KoeSpace.s16),
                      decoration: BoxDecoration(
                        color: scheme.outline,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  Text('Study Settings', style: KoeType.pageTitle),
                  const SizedBox(height: KoeSpace.s4),
                  Text(
                    'Tune review pacing, voice speed, and appearance.',
                    style: KoeType.body.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: KoeSpace.s16),
                  Text(
                    'FSRS RETENTION TARGET',
                    style: KoeType.label(scheme.primary),
                  ),
                  const SizedBox(height: KoeSpace.s8),
                  Wrap(
                    spacing: KoeSpace.s8,
                    runSpacing: KoeSpace.s8,
                    children: [
                      for (final opt in const [0.85, 0.90, 0.95])
                        ChoiceChip(
                          label: Text('${(opt * 100).round()}%'),
                          selected: (_retention - opt).abs() < 0.01,
                          onSelected: (_) async {
                            HapticFeedback.selectionClick();
                            setState(() => _retention = opt);
                            await AppDatabase.instance.setSetting(
                              'fsrs_retention_target',
                              opt.toStringAsFixed(2),
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: KoeSpace.s16),
                  Text(
                    'DAILY NEW ANKI CARDS',
                    style: KoeType.label(scheme.primary),
                  ),
                  const SizedBox(height: KoeSpace.s8),
                  Wrap(
                    spacing: KoeSpace.s8,
                    runSpacing: KoeSpace.s8,
                    children: [
                      for (final cap in const [10, 20, 30, 50])
                        ChoiceChip(
                          label: Text('$cap / day'),
                          selected: _newPerDay == cap,
                          onSelected: (_) async {
                            HapticFeedback.selectionClick();
                            setState(() => _newPerDay = cap);
                            await AppDatabase.instance.setSetting(
                              'fsrs_new_per_day',
                              '$cap',
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: KoeSpace.s16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'VOICE SPEED (OFFLINE TTS)',
                          style: KoeType.label(scheme.primary),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => TtsService.instance.speak(
                          'こんにちは、今日も一緒に練習しよう。',
                          rateMultiplier: _ttsRate,
                        ),
                        icon: const Icon(Icons.volume_up_rounded, size: 17),
                        label: const Text('Test voice'),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: KoeSpace.s8,
                    runSpacing: KoeSpace.s8,
                    children: [
                      for (final rate in const [0.75, 0.9, 1.0, 1.15])
                        ChoiceChip(
                          label: Text('$rate×'),
                          selected: (_ttsRate - rate).abs() < 0.02,
                          onSelected: (_) async {
                            HapticFeedback.selectionClick();
                            setState(() => _ttsRate = rate);
                            await AppDatabase.instance.setSetting(
                              'tts_rate',
                              rate.toStringAsFixed(2),
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: KoeSpace.s12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Auto-play audio on Anki reveal'),
                    value: _autoPlay,
                    onChanged: (v) async {
                      setState(() => _autoPlay = v);
                      await AppDatabase.instance.setBoolSetting(
                        'anki_autoplay',
                        v,
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Show Romaji in Speaking'),
                    value: _showRomaji,
                    onChanged: (v) async {
                      setState(() => _showRomaji = v);
                      await AppDatabase.instance.setBoolSetting(
                        'speak_romaji',
                        v,
                      );
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      isDark ? 'Midnight Mist (Dark)' : 'Soft Calm (Light)',
                    ),
                    subtitle: const Text('Tap to switch daylight & dark modes'),
                    value: isDark,
                    onChanged: (_) {
                      HapticFeedback.selectionClick();
                      toggleThemeMode();
                    },
                  ),
                ],
              ),
            ),
    );
  }
}
