import 'dart:async';

import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/stream_choice.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// Sets which version (Sub or Dub) and which mirror a title streams and
/// downloads. [loadStreams] asks the source for an episode's streams, to
/// learn the mirrors' names.
Future<void> showStreamChoiceSheet(
  BuildContext context, {
  required int mangaId,
  required Future<List<Video>> Function() loadStreams,
}) async {
  var choice = StreamChoice.of(mangaId);
  if (choice.audio == null && choice.server == null) {
    // Picked in the player by a version that did not keep the two apart.
    final picked = await MiningPreferences.getVideoStreamPreference(mangaId);
    final server = streamServerOf(picked);
    choice = StreamChoice(
      audio: streamAudioOf(picked),
      server: server.isEmpty ? null : server,
    );
  }
  if (!context.mounted) return;
  await showShioriSheet<void>(
    context,
    title: 'Audio & server',
    builder: (_) => StreamChoicePanel(
      mangaId: mangaId,
      initial: choice,
      loadStreams: loadStreams,
    ),
  );
}

class StreamChoicePanel extends StatefulWidget {
  const StreamChoicePanel({
    super.key,
    required this.mangaId,
    required this.initial,
    required this.loadStreams,
  });

  final int mangaId;
  final StreamChoice initial;
  final Future<List<Video>> Function() loadStreams;

  @override
  State<StreamChoicePanel> createState() => _StreamChoicePanelState();
}

class _StreamChoicePanelState extends State<StreamChoicePanel> {
  late StreamChoice _choice = widget.initial;
  late List<String> _servers = knownStreamServers(widget.mangaId);
  bool _loading = false;
  String? _note;

  void _set(StreamChoice choice, {bool auto = false}) {
    setState(() => _choice = choice);
    unawaited(choice.save(widget.mangaId));
    if (auto) unawaited(forgetPickedStream(widget.mangaId));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _note = null;
    });
    var found = const <String>[];
    String? note;
    try {
      final videos = await widget.loadStreams();
      found = streamServersIn(videos);
      await rememberStreamServers(widget.mangaId, videos);
      if (found.isEmpty) note = 'The source names no servers.';
    } catch (error) {
      note = 'Could not load the servers: $error';
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _note = note;
      _servers = {..._servers, ...found}.toList();
    });
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onTap(),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.shiori;
    final audio = _choice.audio;
    final server = _choice.server;
    final servers = [
      ..._servers,
      if (server != null &&
          !_servers.any((s) => s.toLowerCase() == server.toLowerCase()))
        server,
    ];
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(
        top: ShioriSpace.s8,
        bottom: ShioriSpace.s4,
      ),
      child: Text(text, style: tokens.text.card),
    );
    Widget hint(String text) => Text(
      text,
      style: tokens.text.meta.copyWith(color: tokens.color.fgMuted),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        ShioriSpace.s16,
        0,
        ShioriSpace.s16,
        ShioriSpace.s16,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading('Audio'),
            Wrap(
              spacing: ShioriSpace.s8,
              children: [
                _chip(
                  'Auto',
                  audio == null,
                  () => _set(StreamChoice(server: _choice.server), auto: true),
                ),
                for (final version in StreamAudio.values)
                  _chip(
                    version.label,
                    audio == version,
                    () => _set(
                      StreamChoice(audio: version, server: _choice.server),
                    ),
                  ),
              ],
            ),
            hint(
              audio?.description ??
                  'The first stream the source lists. The extension settings '
                      'can change that order.',
            ),
            heading('Server'),
            Wrap(
              spacing: ShioriSpace.s8,
              children: [
                _chip(
                  'Auto',
                  server == null,
                  () => _set(StreamChoice(audio: _choice.audio), auto: true),
                ),
                for (final name in servers)
                  _chip(
                    name,
                    name.toLowerCase() == server?.toLowerCase(),
                    () =>
                        _set(StreamChoice(audio: _choice.audio, server: name)),
                  ),
              ],
            ),
            hint(
              'If the chosen server does not have an episode, another one is '
              'used.',
            ),
            const SizedBox(height: ShioriSpace.s8),
            TextButton.icon(
              onPressed: _loading ? null : _load,
              icon: _loading
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: Text(_loading ? 'Loading servers…' : 'Load servers'),
            ),
            if (_note case final note?) hint(note),
            const SizedBox(height: ShioriSpace.s8),
            hint(
              'Used for streaming and for new downloads of this title. '
              'Episodes already downloaded keep their audio.',
            ),
          ],
        ),
      ),
    );
  }
}
