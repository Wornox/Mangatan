import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/mining/sentence_translation.dart';
import 'package:material_ui/material_ui.dart';

/// The English of a whole sentence, followed by each of its words.
class SentenceTranslationPanel extends StatefulWidget {
  const SentenceTranslationPanel({
    super.key,
    required this.sentence,
    required this.language,
    required this.lookup,
    required this.onWordTap,
    this.translator,
  });

  final String sentence;

  /// The language [sentence] is written in.
  final String language;
  final SentenceLookup lookup;

  /// Opens the full dictionary entry of a word, shown at the given place in
  /// global coordinates.
  final void Function(String word, Rect globalRect) onWordTap;
  final SentenceTranslator? translator;

  @override
  State<SentenceTranslationPanel> createState() =>
      _SentenceTranslationPanelState();
}

class _SentenceTranslationPanelState extends State<SentenceTranslationPanel> {
  late Future<String> _translation = _translate();
  late final Future<List<SentenceWord>> _words = breakDownSentence(
    widget.sentence,
    widget.lookup,
  );

  Future<String> _translate() => (widget.translator ?? SentenceTranslator())
      .translate(widget.sentence, from: widget.language);

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Material(
      color: theme.colorScheme.surface,
      child: SelectionArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Text(widget.sentence, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            FutureBuilder<String>(
              future: _translation,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const _Loading();
                }
                final translation = snapshot.data;
                if (translation == null) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.sentence_translation_failed,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _translation = _translate();
                        }),
                        child: Text(l10n.retry),
                      ),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(translation, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      l10n.sentence_translated_by,
                      style: theme.textTheme.labelSmall?.copyWith(color: muted),
                    ),
                  ],
                );
              },
            ),
            const Divider(height: 24),
            Text(
              l10n.sentence_word_by_word,
              style: theme.textTheme.labelLarge?.copyWith(color: muted),
            ),
            const SizedBox(height: 4),
            FutureBuilder<List<SentenceWord>>(
              future: _words,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const _Loading();
                }
                final words = snapshot.data ?? const <SentenceWord>[];
                if (words.isEmpty) {
                  return Text(
                    l10n.sentence_no_words,
                    style: theme.textTheme.bodyMedium,
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final word in words)
                      _WordRow(word: word, onTap: widget.onWordTap),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 8),
    child: LinearProgressIndicator(),
  );
}

class _WordRow extends StatelessWidget {
  const _WordRow({required this.word, required this.onTap});

  final SentenceWord word;
  final void Function(String word, Rect globalRect) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final reading = word.reading.isEmpty || word.reading == word.expression
        ? ''
        : word.reading;
    // 食べた is explained as its dictionary form, 食べる, and what was done to
    // it.
    final form = [
      if (word.expression != word.surface) word.expression,
      if (reading.isNotEmpty) reading,
    ].join(' · ');
    final kind = [...word.wordTypes, ...word.forms].join(', ');
    return InkWell(
      onTap: () {
        final box = context.findRenderObject()! as RenderBox;
        onTap(word.surface, box.localToGlobal(Offset.zero) & box.size);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(word.surface, style: theme.textTheme.titleMedium),
                if (form.isNotEmpty) Text(form, style: muted),
              ],
            ),
            if (kind.isNotEmpty) Text(kind, style: muted),
            for (final (index, meaning) in word.meanings.indexed)
              Text(
                word.meanings.length > 1 ? '${index + 1}. $meaning' : meaning,
                style: theme.textTheme.bodyMedium,
              ),
          ],
        ),
      ),
    );
  }
}
