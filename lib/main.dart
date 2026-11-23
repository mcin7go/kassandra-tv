import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:kassandra_android_tv/shared/shared.dart';

import 'app_root.dart';
import 'setup/local_config.dart';
import 'setup/setup_store.dart';
import 'features/boiler/boiler_page.dart';
import 'features/cameras/cameras_page.dart';
import 'features/controls/controls_page.dart';
import 'features/dom/dom_page.dart';
import 'features/dom/ha_actions.dart';
import 'features/ford/ford_page.dart';
import 'features/heating/heating_page.dart';
import 'features/heating/setpoint_control.dart';
import 'features/solar/solar_page.dart';
import 'features/water/water_page.dart';
import 'features/weather/weather_page.dart';
import 'tv_shell/tv_canvas.dart';
import 'tv_shell/tv_shell.dart';

/// `--dart-define=KASSANDRA_DEMO=true`: start in the fictional demo house.
const kDemo = bool.fromEnvironment('KASSANDRA_DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final home = await loadHomeFile(onError: (e) => debugPrint('Kassandra: $kHomeConfigAsset ignored: $e'));
  // Desktop: kassandra.ini / home.json next to the program.
  final local = await LocalConfig.load();
  for (final p in local?.problems ?? const <String>[]) {
    debugPrint('Kassandra: $p');
  }
  I18n.lang = I18n.pick(
    configured: local?.home?.language ?? home?.language ?? const String.fromEnvironment('KASSANDRA_LANG'),
    deviceLanguage: WidgetsBinding.instance.platformDispatcher.locale.languageCode,
  );
  // Every `http.Client()` in the app comes from AppHttp: the network, or the demo house.
  http.runWithClient(
    () => runApp(KassandraRoot(store: PrefsSetupStore(), bundledHome: home, local: local, startInDemo: kDemo)),
    AppHttp.create,
  );
}

/// Kassandra for Android TV. Tabs appear for what the household has in Home Assistant:
/// Dom · Sterowanie · Kamery · Pogoda · Ogrzewanie · Woda · Ford · PV · Vaillant.
class KassandraTvApp extends StatefulWidget {
  /// Overrides for tests / demo builds; default reads `.env` via `--dart-define`.
  final HaConfig haConfig;
  final DashboardSource? source;

  /// The household file (`assets/config/home.json`); sections it leaves out are discovered.
  final HomeConfig? home;

  /// Area / floor lookup for discovery (tests inject a fake).
  final Future<HaLayout> Function(HaConfig config)? layout;

  /// A ready reader instead of connecting to [haConfig] (demo mode, screenshots).
  final HaReader? reader;

  /// Opens the setup screen (gear in the header); null hides the gear.
  final VoidCallback? onSettings;

  const KassandraTvApp({
    super.key,
    this.haConfig = const HaConfig.environment(),
    this.source,
    this.home,
    this.layout,
    this.reader,
    this.onSettings,
  });

  @override
  State<KassandraTvApp> createState() => _KassandraTvAppState();
}

class _KassandraTvAppState extends State<KassandraTvApp> {
  late final DashboardController dashboard;
  HaReader? ha;
  HaActions? actions;
  var shellKey = GlobalKey<TvShellState>();
  DateTime? _lastHaRoomRefresh;

  /// Discovery ran (once, after the first HA snapshot).
  bool _discovered = false;
  bool _discovering = false;
  String _tabsSignature = '';
  String? _currentTab;

  @override
  void initState() {
    super.initState();
    if (widget.home != null) Home.config = widget.home!;
    final haConfig = widget.haConfig;
    if (haConfig.error == null) {
      ha = widget.reader ?? (HaReader(haConfig)..start());
      actions = HaActions(haConfig);
    }

    // Dom / Ogrzewanie: live HA rooms when configured; else demo (tests / no .env).
    final source = widget.source ?? (ha != null ? HaHomeSource(ha!) : DemoSource());
    dashboard = DashboardController(source)..start();
    ha?.addListener(_onHa);
    // A reader that already has states (demo) never notifies first: discover now.
    if (ha?.entities.isNotEmpty ?? false) _discover();
  }

  void _onHa() {
    if (!_discovered && !_discovering && (ha?.entities.isNotEmpty ?? false)) _discover();
    // Tabs follow what HA has (e.g. the Ford tab once FordPass loads); rebuild only on change.
    if (_discovered && _signature(_modules()) != _tabsSignature) setState(() {});
    if (dashboard.source is! HaHomeSource) return;
    final now = DateTime.now();
    if (_lastHaRoomRefresh != null && now.difference(_lastHaRoomRefresh!) < const Duration(seconds: 2)) {
      return;
    }
    _lastHaRoomRefresh = now;
    dashboard.refresh();
  }

  Future<void> _discover() async {
    final reader = ha;
    if (reader == null) return;
    _discovering = true;
    final layout = await (widget.layout ?? (c) => HaLayoutApi(c).fetch())(widget.haConfig);
    if (!mounted) return;
    final found = discoverHome(reader.entities, layout);
    Home.config = (widget.home ?? HomeConfig.empty).over(found);
    _discovering = false;
    _discovered = true;
    // HaHomeSource reads the rooms from Home.config: refresh shows the discovered ones.
    dashboard.refresh();
    setState(() {});
  }

  /// Modules to show: everything without HA (demo); with HA what it has. Until discovery
  /// finishes only the household file decides (no flicker of empty tabs).
  Set<HomeModule> _modules() {
    final reader = ha;
    if (reader == null) return HomeModule.values.toSet();
    if (!_discovered) {
      final file = widget.home;
      return file == null ? {HomeModule.dom} : fileModules(file);
    }
    return availableModules(Home.config, reader.entities);
  }

  String _signature(Set<HomeModule> m) => [for (final t in _order(m)) t.name].join(',');

  List<HomeModule> _order(Set<HomeModule> available) => tabOrder(available, Home.config.tabs);

  static String _label(HomeModule m) => moduleLabel(m);

  @override
  void dispose() {
    ha?.removeListener(_onHa);
    dashboard.dispose();
    ha?.dispose();
    super.dispose();
  }

  double? _climateTarget(RoomSummary room) {
    final reader = ha;
    if (reader == null) return null;
    String? climateId;
    for (final r in kHaRooms) {
      if (r.id == room.roomId) {
        climateId = r.climate;
        break;
      }
    }
    if (climateId == null) return null;
    final ent = reader.entities[climateId];
    if (ent == null || !ent.available) return null;
    return (ent.attributes['temperature'] as num?)?.toDouble();
  }

  Thermostat? _thermostat(RoomSummary room) {
    for (final r in kHaRooms) {
      if (r.id == room.roomId) return Thermostat.fromHa(ha, r.climate);
    }
    return null;
  }

  Widget _dataNote(BuildContext context) => ListenableBuilder(
    listenable: dashboard,
    builder: (context, _) => Text(
      dashboard.snapshot?.demo ?? false ? tr('Pokoje: dane przykładowe') : tr('Dane: Home Assistant'),
      style: context.text.labelSmall,
    ),
  );

  Widget _boilerNote(BuildContext context) => ListenableBuilder(
    listenable: dashboard,
    builder: (context, _) {
      final h = dashboard.snapshot?.house;
      if (h == null) return SizedBox.shrink();
      String v(Reading r) => r.value == null ? '—' : r.value!.toStringAsFixed(1).replaceAll('.', I18n.decimal);
      return Text(
        tr('Kocioł: zasilanie {flow} °C · powrót {ret} °C · obieg {circuit} / {desired} °C', {
          'flow': v(h.boilerFlow),
          'ret': v(h.boilerReturn),
          'circuit': v(h.circuitFlow),
          'desired': v(h.circuitFlowDesired),
        }),
        style: context.text.labelSmall,
      );
    },
  );

  Map<HomeModule, TvTab> _allTabs() => {
    HomeModule.dom: TvTab(
      label: moduleLabel(HomeModule.dom),
      builder: (_) => DomPage(
        controller: dashboard,
        ha: ha,
        actions: actions,
        onAllControls: () => shellKey.currentState?.goToLabel(_label(HomeModule.controls)),
      ),
      hints: [('◀ ▶ ▲ ▼', tr('poruszanie')), ('OK', tr('otwórz / włącz')), (tr('Wstecz'), tr('zakładki'))],
      note: _dataNote,
    ),
    HomeModule.controls: TvTab(
      label: moduleLabel(HomeModule.controls),
      builder: (_) => ControlsPage(ha: ha, actions: actions),
      hints: [('◀ ▶ ▲ ▼', tr('poruszanie')), ('OK', tr('przełącz / uruchom scenę')), (tr('Wstecz'), tr('zakładki'))],
      note: (context) => Text(tr('Dane i sterowanie: Home Assistant'), style: context.text.labelSmall),
    ),
    HomeModule.cameras: TvTab(
      label: moduleLabel(HomeModule.cameras),
      // video_player has no Windows implementation: snapshots only there.
      builder: (_) => CamerasPage(ha: ha, live: defaultTargetPlatform != TargetPlatform.windows),
      hints: [('◀ ▶ ▲ ▼', tr('wybór obrazu')), ('OK', tr('pełny ekran · obracanie')), (tr('Wstecz'), tr('powrót'))],
      note: (context) => Text(tr('Kamery · Home Assistant'), style: context.text.labelSmall),
    ),
    HomeModule.weather: TvTab(
      label: moduleLabel(HomeModule.weather),
      builder: (_) => WeatherPage(ha: ha),
      hints: [(tr('Wstecz'), tr('zakładki'))],
      note: (context) => Text(tr('Prognoza i temperatura: Home Assistant'), style: context.text.labelSmall),
    ),
    HomeModule.heating: TvTab(
      label: moduleLabel(HomeModule.heating),
      builder: (_) => HeatingPage(
        controller: dashboard,
        target: _climateTarget,
        thermostat: _thermostat,
        onSetTarget: actions == null ? null : (id, v) => actions!.setTemperature(id, v),
      ),
      hints: [('▲ ▼', tr('pokój')), ('▶ OK', tr('temperatura − / +')), (tr('Wstecz'), tr('zakładki'))],
      note: _boilerNote,
    ),
    HomeModule.water: TvTab(
      label: moduleLabel(HomeModule.water),
      builder: (_) => WaterPage(ha: ha),
      hints: [('◀ ▶', tr('godzinowo / dziennie')), ('OK', tr('wybierz')), (tr('Wstecz'), tr('zakładki'))],
      note: (context) => Text(tr('Wodomierz · Home Assistant'), style: context.text.labelSmall),
    ),
    HomeModule.ford: TvTab(
      label: moduleLabel(HomeModule.ford),
      builder: (_) => FordPage(ha: ha, actions: actions),
      hints: [('▲ ▼', tr('akcja')), ('OK', tr('wyślij do auta')), (tr('Wstecz'), tr('zakładki'))],
      note: (context) => Text('FordPass · Home Assistant', style: context.text.labelSmall),
    ),
    HomeModule.solar: TvTab(
      label: moduleLabel(HomeModule.solar),
      builder: (_) => SolarPage(ha: ha),
      hints: [('◀ ▶', tr('panele')), (tr('Wstecz'), tr('zakładki'))],
      note: (context) => Text(tr('Fotowoltaika · Home Assistant'), style: context.text.labelSmall),
    ),
    HomeModule.boiler: TvTab(
      label: moduleLabel(HomeModule.boiler),
      builder: (_) => BoilerPage(ha: ha),
      hints: [('◀ ▶', tr('panele')), (tr('Wstecz'), tr('zakładki'))],
      note: (context) => Text(tr('Piec · eBUSd'), style: context.text.labelSmall),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final order = _order(_modules());
    final signature = [for (final m in order) m.name].join(',');
    if (signature != _tabsSignature) {
      // Tab set changed (discovery finished / a module appeared): new shell, same tab.
      final previous = shellKey.currentState?.currentLabel ?? _currentTab;
      _currentTab = previous;
      if (_tabsSignature.isNotEmpty) shellKey = GlobalKey<TvShellState>();
      _tabsSignature = signature;
    }
    final all = _allTabs();
    final tabs = [for (final m in order) all[m]!];
    final initial = _currentTab == null ? 0 : tabs.indexWhere((t) => t.label == _currentTab);
    return MaterialApp(
      title: 'Kassandra',
      debugShowCheckedModeBanner: false,
      theme: kassandraTvTheme(),
      builder: (context, child) => TvCanvas(
        child: Stack(
          children: [
            child!,
            if (ha != null && widget.onSettings != null) TokenRejected(ha: ha!, onSettings: widget.onSettings!),
          ],
        ),
      ),
      home: TvShell(
        key: shellKey,
        ha: ha,
        initialTab: initial < 0 ? 0 : initial,
        trailing: (context) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutdoorBadge(ha: ha),
            if (widget.onSettings != null) ...[
              const SizedBox(width: 20),
              SettingsButton(onPressed: widget.onSettings!),
            ],
          ],
        ),
        tabs: tabs,
      ),
    );
  }
}

/// Gear in the header: reopens the setup screen (another HA, demo mode, new household file).
class SettingsButton extends StatelessWidget {
  final VoidCallback onPressed;
  const SettingsButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 56,
    child: TvFocusable(
      height: 48,
      radius: 999,
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      child: Center(
        child: Icon(Icons.settings_outlined, size: KTv.icon + 4, color: context.k.secondaryLabel),
      ),
    ),
  );
}

/// Covers the app when HA rejects the token (revoked / expired): the only way on is to set
/// the TV up again, so say so and offer it. Takes the remote's focus while shown.
class TokenRejected extends StatefulWidget {
  final HaReader ha;
  final VoidCallback onSettings;
  const TokenRejected({super.key, required this.ha, required this.onSettings});

  @override
  State<TokenRejected> createState() => _TokenRejectedState();
}

class _TokenRejectedState extends State<TokenRejected> {
  final _scope = FocusScopeNode(debugLabel: 'token rejected');
  bool _shown = false;

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.ha,
    builder: (context, _) {
      final show = widget.ha.authInvalid;
      if (show && !_shown) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _scope.requestFocus();
          _scope.nextFocus();
        });
      }
      _shown = show;
      if (!show) return const SizedBox.shrink();
      final t = context.text;
      return Positioned.fill(
        child: FocusScope(
          node: _scope,
          child: ColoredBox(
            color: Colors.black.withValues(alpha: 0.92),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.key_off_outlined, size: 72, color: context.k.warning),
                  const SizedBox(height: 24),
                  Text(tr('Home Assistant odrzucił token'), style: t.displaySmall),
                  const SizedBox(height: 12),
                  Text(
                    tr('Token mógł zostać usunięty albo wygasł. Połącz telewizor ponownie z telefonu.'),
                    style: t.titleMedium?.copyWith(color: context.k.secondaryLabel),
                  ),
                  const SizedBox(height: 36),
                  SizedBox(
                    width: 420,
                    child: TvChip(
                      icon: Icons.qr_code_2,
                      label: tr('Połącz ponownie'),
                      height: 64,
                      onPressed: widget.onSettings,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
