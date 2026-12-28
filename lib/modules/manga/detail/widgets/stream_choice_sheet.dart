import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/audio_track_label.dart';
import 'package:mangayomi/modules/anime/utils/language_order.dart';
import 'package:mangayomi/modules/anime/utils/stream_choice.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/services/reading_profiles.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// Sets the order of a title's audio and subtitle languages, and its mirror,
/// for streaming and downloads. [loadStreams] asks the source for an episode's
/// streams, to learn the mirrors' names.
Future<void> showStreamChoiceSheet(
  BuildContext context, {
  required int mangaId,
  required Future<List<Video>> Function() loadStreams,
}) async {
  // A stream picked in the player by a version that kept no order.
  final picked = await MiningPreferences.getVideoStreamPreference(mangaId);
  var choice = StreamChoice.of(mangaId).withPicked(picked);
  final server = streamServerOf(picked);
  if (choice.server == null && server.isNotEmpty) {
    choice = choice.withServer(server);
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
  late final _profile = ReadingProfile.series('player', widget.mangaId);

  /// The subtitles picked in the player, which win until the order changes.
  late String _pickedSubtitle = _profile.get('remember', true)
      ? _profile.get('sub', '')
      : '';
  late final _audioDefaults = StreamChoice.audioDefaults();
  late final _subtitleDefaults = StreamChoice.subtitleDefaults();
  bool _loading = false;
  String? _note;

  void _set(StreamChoice choice, {bool forgetPicked = false}) {
    setState(() => _choice = choice);
    unawaited(choice.save(widget.mangaId));
    if (forgetPicked) unawaited(forgetPickedStream(widget.mangaId));
  }

  void _setAudio(LanguageOrder order) {
    // A track picked in the player would win over the order.
    unawaited(_profile.set('audio', null));
    _set(_choice.copyWith(audio: order), forgetPicked: !order.own);
  }

  void _setSubtitles(LanguageOrder order) {
    _pickedSubtitle = '';
    unawaited(_profile.set('sub', null));
    _set(_choice.copyWith(subtitles: order));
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

  void _openSettings(String route) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    unawaited(router.push(route));
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onTap(),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.shiori;
    final server = _choice.server;
    final servers = [
      ..._servers,
      if (server != null &&
          !_servers.any((s) => s.toLowerCase() == server.toLowerCase()))
        server,
    ];
    final subtitles = _choice.subtitles;
    final subtitlePick = _pickedSubtitle.isEmpty
        ? null
        : _pickedSubtitle == 'off'
        ? 'Off'
        : subtitles.codes
                  .where((c) => audioTrackLanguagesMatch(c, _pickedSubtitle))
                  .map(languageLabel)
                  .firstOrNull ??
              _pickedSubtitle;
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
            LanguageDropdown(
              title: 'Audio',
              order: _choice.audio,
              defaults: _audioDefaults,
              onChanged: _setAudio,
              onSettings: () => _openSettings('/playerAudioScreen'),
            ),
            const SizedBox(height: ShioriSpace.s8),
            LanguageDropdown(
              title: 'Subtitles',
              order: subtitles,
              picked: subtitlePick,
              defaults: _subtitleDefaults,
              onChanged: _setSubtitles,
              onSettings: () => _openSettings('/playerMode'),
            ),
            const SizedBox(height: ShioriSpace.s4),
            hint(
              'The first language an episode has is used. Drag to change the '
              'order for this title only.',
            ),
            Padding(
              padding: const EdgeInsets.only(
                top: ShioriSpace.s8,
                bottom: ShioriSpace.s4,
              ),
              child: Text('Server', style: tokens.text.card),
            ),
            Wrap(
              spacing: ShioriSpace.s8,
              children: [
                _chip(
                  'Auto',
                  server == null,
                  () => _set(_choice.withServer(null), forgetPicked: true),
                ),
                for (final name in servers)
                  _chip(
                    name,
                    name.toLowerCase() == server?.toLowerCase(),
                    () => _set(_choice.withServer(name)),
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

/// Opens in place, so its languages can be dragged inside a scrolling sheet.
class LanguageDropdown extends StatefulWidget {
  const LanguageDropdown({
    super.key,
    required this.title,
    required this.order,
    required this.defaults,
    required this.onChanged,
    required this.onSettings,
    this.picked,
  });

  final String title;
  final LanguageOrder order;

  /// The order in Settings, whose languages are always listed.
  final List<String> defaults;

  /// What the player was told to use instead of the order, if anything.
  final String? picked;
  final ValueChanged<LanguageOrder> onChanged;
  final VoidCallback onSettings;

  @override
  State<LanguageDropdown> createState() => _LanguageDropdownState();
}

class _LanguageDropdownState extends State<LanguageDropdown> {
  bool _open = false;

  List<String> get _codes {
    final codes = {...widget.order.codes, ...widget.defaults}.toList();
    return codes.isEmpty ? const ['ja', 'en'] : codes;
  }

  void _move(int from, int to) {
    final codes = [..._codes];
    codes.insert(to, codes.removeAt(from));
    widget.onChanged(LanguageOrder(codes, own: true));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.shiori;
    final order = widget.order;
    final codes = _codes;
    final current =
        widget.picked ??
        (order.codes.isEmpty ? 'Auto' : languageLabel(order.codes.first));
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            title: Text(widget.title),
            subtitle: Text(
              order.own || widget.picked != null
                  ? 'Set for this title'
                  : order.codes.isEmpty
                  ? "The source's order"
                  : 'From Settings',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(current, style: tokens.text.card),
                Icon(_open ? Icons.arrow_drop_up : Icons.arrow_drop_down),
              ],
            ),
            onTap: () => setState(() => _open = !_open),
          ),
          if (_open) ...[
            const Divider(height: 1),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: codes.length,
              onReorderItem: _move,
              itemBuilder: (context, index) {
                final code = codes[index];
                return ReorderableDelayedDragStartListener(
                  key: ValueKey(code),
                  index: index,
                  child: ListTile(
                    leading: Text('${index + 1}', style: tokens.text.card),
                    title: Text(languageLabel(code)),
                    onTap: () => _move(index, 0),
                    trailing: ReorderableDragStartListener(
                      index: index,
                      child: const MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: Icon(Icons.drag_handle),
                      ),
                    ),
                  ),
                );
              },
            ),
            const Divider(height: 1),
            if (order.own || widget.picked != null)
              ListTile(
                leading: const Icon(Icons.restart_alt),
                title: const Text('Follow Settings again'),
                onTap: () => widget.onChanged(LanguageOrder(widget.defaults)),
              ),
            ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: const Text('Settings'),
              onTap: widget.onSettings,
            ),
          ],
        ],
      ),
    );
  }
}
