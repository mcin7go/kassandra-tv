import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'demo/demo_home.dart';
import 'main.dart';
import 'setup/setup_screen.dart';
import 'setup/local_config.dart';
import 'setup/setup_store.dart';
import 'shared/shared.dart';
import 'tv_shell/tv_canvas.dart';

/// Which HTTP client `http.Client()` gives inside the app: the demo house while demo mode
/// is on, the network otherwise. Installed once around the whole app (`http.runWithClient`),
/// so demo mode can be switched on from the setup screen at run time.
abstract final class AppHttp {
  static DemoHome? demo;
  static http.Client create() => demo?.client ?? IOClient();
}

enum _Phase { loading, setup, app, demo }

/// Decides what the TV shows: the setup screen (no Home Assistant yet), Kassandra, or the
/// demo house. Settings (gear in the header) reopen the setup screen.
class KassandraRoot extends StatefulWidget {
  final SetupStore store;

  /// Build-time address + token (`--dart-define-from-file=.env`); a setup saved on the TV wins.
  final HaConfig envConfig;

  /// `assets/config/home.json`, if the build has one.
  final HomeConfig? bundledHome;

  /// `kassandra.ini` / `home.json` next to the program (desktop). They win over everything else.
  final LocalConfig? local;

  /// Start in demo mode (`--dart-define=KASSANDRA_DEMO=true`).
  final bool startInDemo;

  const KassandraRoot({
    super.key,
    required this.store,
    this.envConfig = const HaConfig.environment(),
    this.bundledHome,
    this.local,
    this.startInDemo = false,
  });

  @override
  State<KassandraRoot> createState() => _KassandraRootState();
}

class _KassandraRootState extends State<KassandraRoot> {
  _Phase _phase = _Phase.loading;
  _Phase _before = _Phase.app;
  SavedSetup? _saved;
  String? _notice;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.startInDemo) return _go(_Phase.demo);
    final local = widget.local;
    if (local?.ha != null) return _go(_Phase.app);
    if (local != null && local.problems.isNotEmpty) {
      // A kassandra.ini that does not work: say why instead of quietly using other settings.
      _notice = local.problems.join(' · ');
      return _go(_Phase.setup);
    }
    SavedSetup? saved;
    try {
      saved = await widget.store.load();
    } catch (_) {
      saved = null; // unreadable storage: set up again
    }
    if (!mounted) return;
    _saved = saved;
    final usable = (saved != null && saved.config.error == null) || widget.envConfig.error == null;
    _go(usable ? _Phase.app : _Phase.setup);
  }

  void _go(_Phase phase) {
    if (phase == _Phase.demo) {
      AppHttp.demo = DemoHome();
    } else if (phase == _Phase.app) {
      AppHttp.demo = null;
    }
    setState(() {
      if (phase == _Phase.setup) _before = _phase;
      _phase = phase;
      _generation++;
    });
  }

  HaConfig get _config {
    final file = widget.local?.ha;
    if (file != null) return file;
    final s = _saved;
    return s != null && s.config.error == null ? s.config : widget.envConfig;
  }

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case _Phase.loading:
        return const ColoredBox(color: Colors.black);
      case _Phase.setup:
        final canGoBack = _before == _Phase.app || _before == _Phase.demo;
        return MaterialApp(
          title: 'Kassandra',
          debugShowCheckedModeBanner: false,
          theme: kassandraTvTheme(),
          builder: (context, child) => TvCanvas(child: child!),
          home: SetupScreen(
            key: ValueKey(_generation),
            store: widget.store,
            current: _saved,
            notice: _notice,
            onConfigured: (s) {
              _saved = s;
              _notice = null;
              _go(_Phase.app);
            },
            onDemo: () => _go(_Phase.demo),
            onCancel: canGoBack && (_before == _Phase.demo || _config.error == null) ? () => _go(_before) : null,
          ),
        );
      case _Phase.app:
        final home = widget.local?.home ?? _saved?.home ?? widget.bundledHome;
        final language = (widget.local?.home ?? _saved?.home)?.language;
        if (language != null) I18n.lang = I18n.pick(configured: language);
        return KassandraTvApp(
          key: ValueKey(_generation),
          haConfig: _config,
          home: home,
          onSettings: () => _go(_Phase.setup),
        );
      case _Phase.demo:
        final demo = AppHttp.demo ??= DemoHome();
        return KassandraTvApp(
          key: ValueKey(_generation),
          haConfig: DemoHome.config,
          reader: demo.reader,
          home: DemoHome.homeFile,
          onSettings: () => _go(_Phase.setup),
        );
    }
  }
}
