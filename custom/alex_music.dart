import 'dart:async';
import 'package:flutter/material.dart';
import 'main.dart';
import 'alex_account.dart';

class AlexMusicTile extends StatelessWidget {
  const AlexMusicTile({super.key});
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: const Icon(Icons.library_music_outlined),
    title: const Text('AlexLMP Music'),
    subtitle: const Text('Independent music catalog'),
    trailing: const Icon(Icons.chevron_right),
    onTap: () { appState.setB('alex_music_home', true); Navigator.of(context).pop(); },
  ));
}

class AlexMusicScreen extends StatefulWidget {
  const AlexMusicScreen({super.key});
  @override
  State<AlexMusicScreen> createState() => _AlexMusicScreenState();
}

class _AlexMusicScreenState extends State<AlexMusicScreen> {
  final account = AlexAccount.instance;
  List<Map<String, dynamic>> rows = [];
  String query = '';
  bool loading = true;
  bool failed = false;
  bool _fetching = false;
  int tab = 0;
  static const accent = Color(0xffff567b);
  @override
  void initState() {
    super.initState();
    account.addListener(_ready);
    unawaited(_load());
  }
  void _ready() {
    if (loading && !account.initializing) unawaited(_load());
  }
  @override
  void dispose() { account.removeListener(_ready); super.dispose(); }
  Future<void> _load() async {
    if (account.initializing || _fetching) return;
    _fetching = true;
    if (mounted) setState(() { loading = true; failed = false; });
    try {
      final client = account.client;
      if (client == null) throw StateError('Catalog unavailable');
      final data = await client.from('alex_music_catalog')
        .select('id,title,artist,album,duration_seconds,audio_url,license,source_page')
        .eq('published', true).order('title').limit(1000);
      if (!mounted) return;
      final next = List<Map<String, dynamic>>.from(data);
      setState(() { rows = next; });
      audioHandler.restoreTracks(next.map(_track).toList());
    } catch (_) {
      if (mounted) setState(() { failed = true; });
    } finally {
      _fetching = false;
      if (mounted) setState(() { loading = false; });
    }
  }
  TrackItem _track(Map<String, dynamic> r) => TrackItem(
    id: 'ax_${r['id']}', title: r['title'] as String, artist: r['artist'] as String,
    album: r['album'] as String, durationSeconds: r['duration_seconds'] as int,
    artColors: kArtPalettes[0].colors, source: r['audio_url'] as String);
  void _play(TrackItem t) {
    final track = audioHandler.ensureInLibrary(t);
    unawaited(audioHandler.playTrackById(track.id));
    openPlayer(context);
  }
  Widget _art(TrackItem t, {double size = 56}) {
    final colors = [const Color(0xffb64360), const Color(0xff4a597d), const Color(0xff4f826e)];
    final c = colors[t.id.hashCode.abs() % colors.length];
    return Container(width: size, height: size,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(colors: [c, const Color(0xff171720)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: const Icon(Icons.graphic_eq_rounded, color: Colors.white70));
  }
  Widget _song(TrackItem t) => ListTile(
    contentPadding: const EdgeInsets.symmetric(vertical: 3),
    leading: _art(t), title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
    onTap: () => _play(t),
    onLongPress: () => showAddToPlaylistSheet(context, audioHandler.ensureInLibrary(t)),
    trailing: IconButton(tooltip: 'Like song', icon: Icon(appState.isLiked(t.id) ? Icons.favorite : Icons.favorite_border, color: accent),
      onPressed: () { audioHandler.ensureInLibrary(t); appState.toggleLike(t.id); }));
  @override
  Widget build(BuildContext context) {
    final catalog = rows.map(_track).toList();
    final songs = tab == 2 ? audioHandler.tracks.where((t) => appState.isLiked(t.id)).toList()
      : catalog.where((t) => '${t.title} ${t.artist} ${t.album}'.toLowerCase().contains(query.toLowerCase())).toList();
    final current = audioHandler.currentTrack;
    return Scaffold(
      backgroundColor: const Color(0xff101014),
      appBar: AppBar(backgroundColor: const Color(0xff101014), automaticallyImplyLeading: false,
        title: const Text('AlexLMP', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: -1)),
        actions: [
          IconButton(tooltip: 'Account', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AlexAccountScreen())), icon: const Icon(Icons.account_circle_outlined)),
          IconButton(tooltip: 'Settings', onPressed: () => showSettingsSheet(context), icon: const Icon(Icons.settings_outlined)),
        ]),
      body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
        if (tab == 0) ...[
          const Text('DISCOVER', style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 2)),
          const SizedBox(height: 10),
          Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), gradient: const LinearGradient(colors: [Color(0xff722c49), Color(0xff252036)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.headphones_rounded, size: 42),
              const SizedBox(height: 20),
              const Text('Music, on your terms.', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1.1)),
              const SizedBox(height: 8),
              const Text('Explore our independent starter catalog.'),
              const SizedBox(height: 18),
              FilledButton.icon(onPressed: catalog.isEmpty ? null : () => _play(catalog.first), icon: const Icon(Icons.play_arrow_rounded), label: const Text('Start listening')),
            ])),
          const SizedBox(height: 26),
          const Text('Featured recordings', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ],
        if (tab == 1) ...[
          const Text('Search', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
          const SizedBox(height: 14),
          TextField(onChanged: (v) => setState(() => query = v), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Songs, artists, albums', border: OutlineInputBorder())),
        ],
        if (tab == 2) ...[
          const Text('Your library', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
          const SizedBox(height: 14),
          for (final p in appState.playlists)
            ExpansionTile(leading: const Icon(Icons.queue_music_rounded), title: Text(p.name), subtitle: Text('${p.trackIds.length} songs'),
              children: [for (final id in p.trackIds) if (audioHandler.trackById(id) != null) _song(audioHandler.trackById(id)!)]),
          const SizedBox(height: 18),
          const Text('Liked songs', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ],
        const SizedBox(height: 12),
        if (loading) const LinearProgressIndicator(),
        if (failed) OutlinedButton(onPressed: _load, child: const Text('Catalog unavailable • Retry')),
        if (!loading && !failed && songs.isEmpty) const Text('Nothing here yet.'),
        for (final t in songs) _song(t),
        if (tab != 2) const Padding(padding: EdgeInsets.only(top: 20), child: Text('Starter recordings: CC0 • Wikimedia Commons. Recording credits are listed in the catalog.', style: TextStyle(color: Colors.white54, fontSize: 12))),
        TextButton(onPressed: () => appState.setB('alex_music_home', false), child: const Text('Open existing player & sources')),
      ])),
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        if (current != null) Container(margin: const EdgeInsets.symmetric(horizontal: 10), decoration: BoxDecoration(color: const Color(0xff26232d), borderRadius: BorderRadius.circular(14)),
          child: ListTile(leading: _art(current, size: 42), title: Text(current.title, maxLines: 1), subtitle: Text(current.artist, maxLines: 1),
            onTap: () => openPlayer(context),
            trailing: StreamBuilder<bool>(stream: audioHandler.player.playingStream, initialData: audioHandler.player.playing,
              builder: (_, s) => IconButton(icon: Icon(s.data == true ? Icons.pause : Icons.play_arrow), onPressed: () { if (s.data == true) { audioHandler.pause(); } else { audioHandler.play(); } })))),
        NavigationBar(backgroundColor: const Color(0xff18181e), selectedIndex: tab, onDestinationSelected: (v) => setState(() { tab = v; query = ''; }), destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
          NavigationDestination(icon: Icon(Icons.library_music_outlined), label: 'Library'),
        ]),
      ]),
    );
  }
}
