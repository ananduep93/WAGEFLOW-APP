import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class Release {
  final String version, digest;
  final int size;
  const Release(this.version, this.digest, this.size);

  static Release? newer(Map<String, dynamic> data, String installed) {
    if (data['draft'] != false || data['prerelease'] != false) return null;
    final tag = data['tag_name'] as String;
    if (!RegExp(r'^v\d+\.\d+\.\d+$').hasMatch(tag)) return null;
    final version = tag.substring(1);
    final a = version.split('.').map(int.parse).toList();
    final b = installed.split('.').map(int.parse).toList();
    if (b.length != 3) return null;
    for (var i = 0; i < 3; i++) {
      if (a[i] < b[i]) return null;
      if (a[i] > b[i]) break;
      if (i == 2) return null;
    }
    final asset = (data['assets'] as List).singleWhere((item) =>
        item['name'] == 'Kooli-$version.apk' && item['state'] == 'uploaded');
    final digest = asset['digest'] as String;
    final size = asset['size'] as int;
    if (!RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest) ||
        size <= 0 ||
        size > 250000000) {
      throw const FormatException('Invalid release asset');
    }
    return Release(version, digest.substring(7), size);
  }

  static Future<Release?> latest(String installed) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = 'Kooli/$installed';
    try {
      final req = await client.getUrl(Uri.https(
          'api.github.com', '/repos/ananduep93/WAGEFLOW-APP/releases/latest'));
      final response = await req.close().timeout(const Duration(seconds: 12));
      if (response.statusCode == 404) return null;
      if (response.statusCode != 200) {
        throw const HttpException('Release service unavailable');
      }
      final json = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 10));
      return newer(jsonDecode(json), installed);
    } finally {
      client.close(force: true);
    }
  }
}

class UpdateGate extends StatefulWidget {
  final Widget child;
  const UpdateGate({super.key, required this.child});
  static bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static void check(BuildContext context) =>
      context.findAncestorStateOfType<_UpdateGateState>()?._check(manual: true);
  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  static const channel = MethodChannel('wageflow/updates');
  static DateTime? _checked;
  bool _busy = false;
  Release? _waiting;
  @override
  void initState() {
    super.initState();
    if (UpdateGate.android && kReleaseMode) {
      WidgetsBinding.instance.addObserver(this);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _check();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _check({bool manual = false}) async {
    if (!kReleaseMode) {
      if (manual) _message('Updates are available in signed release builds.');
      return;
    }
    if (_busy) {
      if (manual) _message('Update already in progress.');
      return;
    }
    final now = DateTime.now();
    final waiting = _waiting;
    if (!manual &&
        waiting == null &&
        _checked != null &&
        now.difference(_checked!) < const Duration(hours: 6)) {
      return;
    }
    _busy = true;
    _waiting = null;
    _checked = now;
    try {
      if (manual) _message('Checking GitHub Releases…');
      final info = (await channel.invokeMapMethod<String, dynamic>('info'))!;
      final version = info['version'] as String;
      final allowed = info['allowed'] == true;
      final release = waiting ?? await Release.latest(version);
      if (!mounted) return;
      if (release == null) {
        if (manual) _message('Kooli $version is up to date.');
        return;
      }
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        _checked = null;
        return;
      }
      if (waiting != null && !allowed) {
        _message('Installation permission was not granted.');
        return;
      }
      if (waiting == null && (manual || !allowed || info['metered'] == true)) {
        final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: Text('Update to Kooli ${release.version}?'),
                    content: Text(
                        'Download the signed APK (${(release.size / 1048576).ceil()} MB) from GitHub. Save any edits first. ${allowed ? "The app may restart." : "Allow installs from Kooli on the next screen. Future updates can install automatically on unmetered networks."}'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Later')),
                      ElevatedButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text(allowed ? 'Update' : 'Continue'))
                    ]));
        if (ok != true || !mounted) return;
      }
      if (!allowed) {
        _waiting = release;
        await channel.invokeMethod('permission');
        return;
      }
      _downloading = true;
      _message('Downloading Kooli ${release.version}…');
      await channel.invokeMethod('install', {
        'version': release.version,
        'digest': release.digest,
        'size': release.size
      });
    } catch (_) {
      _waiting = null;
      if (manual || waiting != null || _downloading) {
        _message('Could not update Kooli. Try again in Settings.');
      }
    } finally {
      _busy = false;
      _downloading = false;
    }
  }

  bool _downloading = false;
  @override
  Widget build(BuildContext context) => widget.child;
}
