import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'alex_account.dart';

/// Account-scoped backup, not a media server. No automatic destructive restore.
class AlexCloudBackup extends ChangeNotifier {
  static final instance = AlexCloudBackup._();
  AlexCloudBackup._();
  Map<String, dynamic> Function()? capture;
  Future<void> Function(Map<String, dynamic>)? restore;
  String? _owner;
  int? _revision;
  String? _last;
  Timer? _timer;
  bool busy = false;
  bool enabled = false;
  bool conflict = false;
  String status = 'Cloud backup is off.';
  final account = AlexAccount.instance;

  void initialize({
    required Map<String, dynamic> Function() capture,
    required Future<void> Function(Map<String, dynamic>) restore,
  }) {
    this.capture = capture;
    this.restore = restore;
    account.addListener(_accountChanged);
    _timer ??= Timer.periodic(const Duration(seconds: 60), (_) {
      if (enabled && !busy && !conflict) unawaited(save());
    });
  }

  void _accountChanged() {
    if (_owner != account.user?.id) {
      enabled = false;
      conflict = false;
      _owner = null;
      _revision = null;
      _last = null;
      status = 'Cloud backup is off. Enable it for this account.';
      notifyListeners();
    }
  }

  void disable() {
    enabled = false;
    status = 'Automatic cloud backup paused.';
    notifyListeners();
  }

  Future<Map<String, dynamic>?> _read(SupabaseClient client, String id) async {
    return await client.from('alex_library_backups')
      .select('revision,payload').eq('user_id', id).maybeSingle();
  }

  Future<void> enable() async {
    if (busy || account.user == null || capture == null) return;
    final id = account.user!.id;
    final client = account.client!;
    busy = true;
    notifyListeners();
    try {
      final row = await _read(client, id);
      if (account.user?.id != id) return;
      _owner = id;
      _revision = row?['revision'] as int?;
      _last = row == null ? null : jsonEncode(row['payload']);
      if (row != null) {
        // An existing backup is never replaced simply because a user signed in.
        conflict = true;
        enabled = false;
        status = 'Existing cloud library found. Restore it before enabling backup.';
      } else {
        enabled = true;
        conflict = false;
        status = 'Cloud backup enabled.';
      }
    } catch (_) {
      status = 'Could not connect to cloud backup. Local music is unaffected.';
    } finally {
      busy = false;
      notifyListeners();
    }
    if (enabled) await save();
  }

  Future<void> save() async {
    if (!enabled || busy || conflict || _owner == null ||
        account.user?.id != _owner || capture == null) return;
    final id = _owner!;
    final client = account.client!;
    busy = true;
    notifyListeners();
    try {
      final payload = capture!();
      final serialized = jsonEncode(payload);
      if (serialized == _last) return;
      if (utf8.encode(serialized).length > 2000000) {
        status = 'Backup is too large. No cloud data was overwritten.';
        return;
      }
      final revision = await client.rpc('alex_save_library', params: {
        'expected_owner': id,
        'expected_revision': _revision,
        'new_payload': payload,
      }) as int;
      if (account.user?.id != id || _owner != id) return;
      if (revision < 0) {
        conflict = true;
        enabled = false;
        status = 'Another device changed the cloud backup. Restore before saving again.';
        return;
      }
      _revision = revision;
      _last = serialized;
      status = 'Saved to AlexLMP Cloud at ${DateTime.now().toLocal().toString().substring(11, 16)}.';
    } catch (_) {
      status = 'Backup failed. Local data is safe; will retry when enabled.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> download() async {
    if (busy || account.user == null || restore == null) return;
    final id = account.user!.id;
    final client = account.client!;
    busy = true;
    enabled = false;
    notifyListeners();
    try {
      final row = await _read(client, id);
      if (account.user?.id != id) return;
      if (row == null) {
        status = 'No cloud library found.';
        return;
      }
      final payload = Map<String, dynamic>.from(row['payload'] as Map);
      await restore!(payload);
      if (account.user?.id != id) return;
      _owner = id;
      _revision = row['revision'] as int;
      _last = jsonEncode(capture!());
      conflict = false;
      enabled = true;
      status = 'Cloud library restored. Automatic backup enabled.';
    } catch (_) {
      status = 'Restore failed. Check your connection and try again.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}

class AlexCloudTile extends StatelessWidget {
  const AlexCloudTile({super.key});
  @override
  Widget build(BuildContext context) {
    final cloud = AlexCloudBackup.instance;
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Your cloud library', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text('Back up streaming playlists, likes, recent songs and listening statistics. No audio, local file paths or provider credentials are uploaded.'),
            const SizedBox(height: 8),
            Text(cloud.status),
            if (cloud.busy) const LinearProgressIndicator(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Automatic backup'),
              value: cloud.enabled,
              onChanged: cloud.busy ? null : (value) {
                if (value) { unawaited(cloud.enable()); } else { cloud.disable(); }
              },
            ),
            OutlinedButton(
              onPressed: cloud.enabled && !cloud.busy ? cloud.save : null,
              child: const Text('Back up now'),
            ),
            OutlinedButton(
              onPressed: cloud.busy ? null : () async {
                final ok = await showDialog<bool>(context: context, builder: (ctx) =>
                  AlertDialog(
                    title: const Text('Restore cloud library?'),
                    content: const Text('This replaces streaming likes, playlists and listening activity on this device with the saved copy. Device-only songs and playlists are kept where possible. Do not restore on a shared device without permission. Unsaved streaming changes may be lost.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restore')),
                    ],
                  ));
                if (ok == true) await cloud.download();
              },
              child: const Text('Restore cloud library'),
            ),
          ]),
        ),
      ),
    );
  }
}
