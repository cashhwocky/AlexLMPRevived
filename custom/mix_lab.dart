import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'main.dart';

/// Mix generation uses only local tracks of known duration; no network or AI.
List<TrackItem> buildTimedMix(
  Iterable<TrackItem> source, int minutes, {
  bool favoritesOnly = false,
  Random? random,
}) {
  if (minutes <= 0) return [];
  final unique = <String, TrackItem>{};
  for (final t in source) {
    if (t.isLocal && t.durationSeconds > 0 &&
        (!favoritesOnly || appState.isLiked(t.id))) {
      unique.putIfAbsent(t.id, () => t);
    }
  }
  final pool = unique.values.toList()..shuffle(random ?? Random());
  final chosen = <TrackItem>[];
  var remaining = minutes * 60;
  String? previousArtist;
  while (pool.isNotEmpty && remaining > 0) {
    var index = pool.indexWhere((t) =>
        t.durationSeconds <= remaining &&
        t.artist.trim().toLowerCase() != previousArtist);
    if (index < 0) {
      index = pool.indexWhere((t) => t.durationSeconds <= remaining);
    }
    if (index < 0) break;
    final t = pool.removeAt(index);
    chosen.add(t);
    previousArtist = t.artist.trim().toLowerCase();
    remaining -= t.durationSeconds;
  }
  return chosen;
}

String _time(Duration d) {
  final seconds = d.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

Future<void> openMixLab(BuildContext context, Iterable<TrackItem> tracks) async {
  final library = tracks.toList();
  var minutes = 30;
  var favorites = false;
  var mix = buildTimedMix(library, minutes);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(builder: (context, update) {
      void regenerate() => update(() {
        mix = buildTimedMix(library, minutes, favoritesOnly: favorites);
      });
      final seconds = mix.fold<int>(0, (total, t) => total + t.durationSeconds);
      final artists = mix.map((t) => t.artist.trim().toLowerCase()).toSet().length;
      return FractionallySizedBox(
        heightFactor: .80,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('MIX LAB', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text('Local music • unique tracks • artist variety'),
            const SizedBox(height: 14),
            Wrap(spacing: 8, children: [
              for (final n in [15, 30, 45, 60, 90])
                ChoiceChip(label: Text('${n}m'), selected: minutes == n,
                    onSelected: (_) { minutes = n; regenerate(); }),
            ]),
            SwitchListTile(contentPadding: EdgeInsets.zero,
              title: const Text('Liked tracks only'), value: favorites,
              onChanged: (v) { favorites = v; regenerate(); }),
            Row(children: [
              Expanded(child: Text('${_time(Duration(seconds: seconds))} / ${minutes}m\n${mix.length} tracks • $artists artists',
                style: Theme.of(context).textTheme.titleMedium)),
              OutlinedButton.icon(onPressed: regenerate,
                icon: const Icon(Icons.casino_outlined), label: const Text('Remix')),
            ]),
            LinearProgressIndicator(value: seconds / (minutes * 60)),
            const SizedBox(height: 10),
            Expanded(child: mix.isEmpty
              ? const Center(child: Text('No eligible local tracks fit. Try another duration or turn off Liked tracks only.'))
              : ListView.builder(itemCount: mix.length, itemBuilder: (_, i) {
                  final t = mix[i];
                  return ListTile(contentPadding: EdgeInsets.zero,
                    leading: Text('${i + 1}'.padLeft(2, '0')),
                    title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Text(_time(Duration(seconds: t.durationSeconds))));
                })),
            SafeArea(top: false, child: Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: mix.isEmpty ? null : () {
                  audioHandler.addToQueue(mix, next: false);
                  Navigator.of(sheet).pop();
                  HapticFeedback.selectionClick();
                }, child: const Text('Add to queue'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(
                onPressed: mix.isEmpty ? null : () {
                  final selected = List<TrackItem>.of(mix);
                  Navigator.of(sheet).pop();
                  audioHandler.playYouTubeList(selected, 0, lockToScope: true);
                  HapticFeedback.selectionClick();
                }, child: const Text('Play mix'))),
            ])),
          ]),
        ),
      );
    }),
  );
}

class _Cue {
  final int millis;
  final String label;
  const _Cue(this.millis, this.label);
  Map<String, dynamic> toJson() => {'ms': millis, 'label': label};
}

List<_Cue> _readCues(String key) {
  try {
    final decoded = jsonDecode(appState.str(key, '[]'));
    if (decoded is! List) return [];
    return decoded.whereType<Map>().where((m) => m['ms'] is int && (m['ms'] as int) >= 0)
      .map((m) => _Cue(m['ms'] as int, (m['label'] ?? '').toString()))
      .take(32).toList()..sort((a, b) => a.millis.compareTo(b.millis));
  } catch (_) { return []; }
}

/// Bookmarks contain just a track id, timestamp and optional user label.
Future<void> openCuePoints(BuildContext context, TrackItem track) async {
  final key = 'track_cues_v1_${track.id}';
  var cues = _readCues(key);
  var label = '';
  void persist() => appState.setStr(key, jsonEncode(cues.map((c) => c.toJson()).toList()));
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(builder: (context, update) {
      return FractionallySizedBox(heightFactor: .72, child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Cue points', style: Theme.of(context).textTheme.headlineSmall),
          Text(track.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 12),
          TextField(onChanged: (v) => label = v, maxLength: 60,
            decoration: const InputDecoration(labelText: 'Optional label (e.g. chorus)')),
          StreamBuilder<Duration>(stream: audioHandler.player.positionStream,
            builder: (_, snapshot) {
              final current = audioHandler.currentTrack?.id == track.id;
              final position = audioHandler.player.position;
              return FilledButton.icon(
                icon: const Icon(Icons.bookmark_add_outlined),
                label: Text(current ? 'Save at ${_time(position)}' : 'Track changed'),
                onPressed: !current || cues.length >= 32 ? null : () {
                  if (audioHandler.currentTrack?.id != track.id) return;
                  final ms = audioHandler.player.position.inMilliseconds;
                  if (ms < 0 || cues.any((c) => (c.millis - ms).abs() < 500)) return;
                  update(() {
                    cues = [...cues, _Cue(ms, label.trim())]..sort((a,b) => a.millis.compareTo(b.millis));
                    persist();
                  });
                  HapticFeedback.selectionClick();
                });
            }),
          const SizedBox(height: 8),
          Text('${cues.length}/32 saved • tap to jump'),
          Expanded(child: cues.isEmpty ? const Center(child: Text('Save a favorite moment to jump back to it later.'))
            : ListView.builder(itemCount: cues.length, itemBuilder: (_, i) {
              final cue = cues[i];
              return ListTile(
                leading: const Icon(Icons.bookmark_rounded),
                title: Text(cue.label.isEmpty ? 'Cue ${i + 1}' : cue.label),
                subtitle: Text(_time(Duration(milliseconds: cue.millis))),
                onTap: () {
                  if (audioHandler.currentTrack?.id != track.id) {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Play this track first.')));
                    return;
                  }
                  final duration = audioHandler.player.duration;
                  if (duration != null && cue.millis > duration.inMilliseconds) return;
                  audioHandler.seek(Duration(milliseconds: cue.millis));
                  Navigator.of(sheet).pop();
                },
                trailing: IconButton(tooltip: 'Remove cue', icon: const Icon(Icons.delete_outline),
                  onPressed: () => update(() { cues = [...cues]..removeAt(i); persist(); })),
              );
            })),
        ]),
      ));
    }),
  );
}
