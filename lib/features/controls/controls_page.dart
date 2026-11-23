import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import '../dom/controls_config.dart';
import '../dom/ha_actions.dart';

/// Sterowanie (docs/preview/sterowanie.html): Hue scenes from HA in horizontal rows
/// (Salon, then the rest), switches, lights in two columns.
/// Live state from [HaReader]; OK calls HA through [HaActions].
class ControlsPage extends StatefulWidget {
  final HaReader? ha;
  final HaActions? actions;
  final List<ControlItem> scenes;
  final List<ControlItem> switches;
  final List<ControlItem> lights;

  ControlsPage({
    super.key,
    required this.ha,
    required this.actions,
    List<ControlItem>? scenes,
    List<ControlItem>? switches,
    List<ControlItem>? lights,
  }) : scenes = scenes ?? kTvScenes,
       switches = switches ?? kTvSwitches,
       lights = lights ?? kTvLights;

  @override
  State<ControlsPage> createState() => _ControlsPageState();
}

class _ControlsPageState extends State<ControlsPage> {
  /// HA scenes are stateless; remember the last one started from this TV.
  String? _activeScene;

  @override
  Widget build(BuildContext context) {
    final reader = widget.ha;
    if (reader == null) return _body(context);
    return ListenableBuilder(listenable: reader, builder: (context, _) => _body(context));
  }

  Widget _body(BuildContext context) {
    final lightsOn = widget.lights.where((l) => _view(l).on).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _scenesCard(context),
        const SizedBox(height: KTv.section),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 520,
                child: TvCard(
                  title: tr('Włączniki'),
                  child: Column(
                    children: [
                      for (final s in widget.switches) ...[_row(s), const SizedBox(height: 12)],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: KTv.section),
              Expanded(
                child: TvCard(
                  title: tr('Lampy'),
                  aside: widget.ha == null
                      ? null
                      : tr('{lightsOn} z {length} włączonych', {'lightsOn': lightsOn, 'length': widget.lights.length}),
                  child: _grid(columns: 2, children: [for (final l in widget.lights) _row(l)]),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _scenesCard(BuildContext context) {
    final groups = sceneGroups(widget.ha, widget.scenes);
    final total = groups.fold<int>(0, (n, g) => n + g.scenes.length);
    final active = lastScene(widget.ha) ?? _activeScene;
    final t = context.text;
    return TvCard(
      title: tr('Sceny Hue'),
      aside: tr('{total} scen · ◀ ▶ przewiń · OK uruchom', {'total': total}),
      padding: const EdgeInsets.fromLTRB(28, 20, 28, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var g = 0; g < groups.length; g++)
            Row(
              children: [
                SizedBox(
                  width: 150,
                  child: Text(groups[g].name, style: t.titleSmall?.copyWith(color: context.k.secondaryLabel)),
                ),
                Expanded(
                  child: SizedBox(
                    height: 62 + 16,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      clipBehavior: Clip.none,
                      itemCount: groups[g].scenes.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, i) {
                        final item = groups[g].scenes[i];
                        return SizedBox(
                          width: 280,
                          child: TvChip(
                            icon: sceneIcon(item.label),
                            label: item.label,
                            active: item.entityId == active,
                            autofocus: g == 0 && i == 0,
                            height: 62,
                            onPressed: () => _scene(item),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _grid({required int columns, required List<Widget> children}) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 12));
      rows.add(
        Row(
          children: [
            for (var c = 0; c < columns; c++) ...[
              if (c > 0) const SizedBox(width: 12),
              Expanded(child: i + c < children.length ? children[i + c] : const SizedBox.shrink()),
            ],
          ],
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }

  Widget _row(ControlItem item) {
    final v = _view(item);
    return TvControlRow(
      icon: controlIcon(item),
      name: item.label,
      state: v.state,
      on: v.on,
      available: v.available,
      height: 70,
      onPressed: () => _toggle(item),
    );
  }

  ControlView _view(ControlItem item) => controlView(item, widget.ha);

  Future<void> _scene(ControlItem item) async {
    if (await _call(() => widget.actions!.activateScene(item.entityId)) && mounted) {
      setState(() => _activeScene = item.entityId);
    }
  }

  Future<void> _toggle(ControlItem item) => _call(() => widget.actions!.toggle(item.entityId));

  Future<bool> _call(Future<void> Function() run) async {
    if (widget.actions == null) {
      _toast(tr('Sterowanie HA niedostępne — sprawdź HA_URL / HA_TOKEN w .env'));
      return false;
    }
    try {
      await run();
      return true;
    } catch (e) {
      _toast(e is HaFailure ? e.message : tr('Błąd HA'));
      return false;
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 3)));
  }
}

/// What a control row shows for an entity.
class ControlView {
  final bool on;
  final bool available;
  final String state;
  const ControlView(this.on, this.available, this.state);
}

/// Maps HA state to the row: lights are feminine ("Włączona · 80%"), switches neuter.
ControlView controlView(ControlItem item, HaReader? ha) {
  if (ha == null) return ControlView(false, false, tr('HA nie skonfigurowany'));
  final e = ha.entities[item.entityId];
  if (e == null) {
    return ha.entities.isEmpty ? ControlView(false, true, ha.status) : ControlView(false, false, tr('Brak w HA'));
  }
  if (!e.available) return ControlView(false, false, tr('Niedostępna w HA'));
  final light = item.domain == 'light';
  final on = e.state == 'on';
  if (!on) return ControlView(false, true, light ? tr('Wyłączona') : tr('Wyłączone'));
  final b = e.attributes['brightness'];
  final pct = b is num && b > 0 ? ' · ${(b / 255 * 100).round().clamp(1, 100)}%' : '';
  return ControlView(true, true, light ? tr('Włączona{pct}', {'pct': pct}) : tr('Włączone'));
}

/// The scene activated most recently from anywhere (HA keeps the last activation time
/// as the scene state).
String? lastScene(HaReader? ha) {
  String? best;
  DateTime? at;
  for (final e in ha?.entities.values ?? const <HaEntity>[]) {
    if (!e.id.startsWith('scene.')) continue;
    final t = DateTime.tryParse(e.state);
    if (t != null && (at == null || t.isAfter(at))) {
      at = t;
      best = e.id;
    }
  }
  return best;
}

/// One horizontal row of scenes.
class SceneGroup {
  final String name;
  final List<ControlItem> scenes;
  const SceneGroup(this.name, this.scenes);
}

/// Hue scenes from HA (entities with `group_name`, i.e. a Hue room), available only.
/// Rows: the biggest room first (Salon), small rooms merged into "Pozostałe" with a room
/// prefix. [favourites] keep their order at the front; the rest follow alphabetically.
/// Without HA data falls back to [favourites].
List<SceneGroup> sceneGroups(HaReader? ha, List<ControlItem> favourites) {
  final byRoom = <String, List<ControlItem>>{};
  for (final e in ha?.entities.values ?? const <HaEntity>[]) {
    // Never-used scenes are 'unknown' in HA — still usable; only 'unavailable' is not.
    if (!e.id.startsWith('scene.') || e.state == 'unavailable') continue;
    final room = e.attributes['group_name'];
    if (room is! String || room.isEmpty) continue;
    var name = e.name;
    if (name.toLowerCase().startsWith(room.toLowerCase())) name = name.substring(room.length);
    name = name.replaceFirst(RegExp(r'^[\s\-·]+'), '').trim();
    if (name.isEmpty) name = room;
    name = name[0].toUpperCase() + name.substring(1);
    byRoom.putIfAbsent(room, () => []).add(ControlItem(e.id, name));
  }

  if (byRoom.isEmpty) {
    final rooms = <String, List<ControlItem>>{};
    for (final f in favourites) {
      final parts = f.label.split(' · ');
      final room = parts.length > 1 ? parts.first : tr('Sceny');
      rooms.putIfAbsent(room, () => []).add(ControlItem(f.entityId, parts.last));
    }
    byRoom.addAll(rooms);
  }

  final favIds = [for (final f in favourites) f.entityId];
  int rank(ControlItem i) {
    final r = favIds.indexOf(i.entityId);
    return r < 0 ? favIds.length : r;
  }

  for (final list in byRoom.values) {
    list.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.label.toLowerCase().compareTo(b.label.toLowerCase());
    });
  }

  final rooms = byRoom.keys.toList()..sort((a, b) => byRoom[b]!.length.compareTo(byRoom[a]!.length));
  final big = [
    for (final r in rooms)
      if (byRoom[r]!.length >= 4) r,
  ];
  final small = [
    for (final r in rooms)
      if (byRoom[r]!.length < 4) r,
  ]..sort();
  return [
    for (final r in big) SceneGroup(r, byRoom[r]!),
    if (small.isNotEmpty)
      SceneGroup(big.isEmpty ? tr('Sceny') : tr('Pozostałe'), [
        for (final r in small)
          for (final i in byRoom[r]!) ControlItem(i.entityId, big.isEmpty ? i.label : '$r · ${i.label}'),
      ]),
  ];
}

IconData sceneIcon(String label) {
  final l = label.toLowerCase();
  if (l.contains('jasne')) return Icons.wb_sunny_outlined;
  if (l.contains('relaks') || l.contains('lampka')) return Icons.nightlight_outlined;
  if (l.contains('czytanie')) return Icons.menu_book_outlined;
  if (l.contains('meczyk')) return Icons.tv_outlined;
  return Icons.auto_awesome_outlined;
}

IconData controlIcon(ControlItem item) {
  final l = item.label.toLowerCase();
  if (item.domain == 'switch' && !l.contains(tr('światło'))) return Icons.power_outlined;
  if (l.contains('led') || l.contains('listwa')) return Icons.linear_scale;
  return Icons.lightbulb_outline;
}
