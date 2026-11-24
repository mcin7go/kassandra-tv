import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import '../controls/controls_page.dart';
import '../room/room_page.dart';
import 'ha_actions.dart';

/// Dom — docs/preview/dom.html (KPI · pokoje · szybkie włączniki · ostrzeżenia · sceny).
class DomPage extends StatelessWidget {
  final DashboardController controller;
  final HaReader? ha;
  final HaActions? actions;
  final VoidCallback? onAllControls;

  const DomPage({super.key, required this.controller, this.ha, this.actions, this.onAllControls});

  @override
  Widget build(BuildContext context) {
    // One builder for both: a widget built once outside the HA builder would be handed back
    // unchanged on every HA event, and Flutter skips rebuilding an identical widget, so the
    // quick switches would stay frozen until the next dashboard refresh.
    return ListenableBuilder(
      listenable: Listenable.merge([controller, ?ha]),
      builder: (context, _) {
        final snap = controller.snapshot;
        final err = controller.error;
        if (snap == null) {
          return Center(
            child: err != null
                ? Text(err, style: context.text.titleLarge?.copyWith(color: context.k.secondaryLabel))
                : const CircularProgressIndicator(),
          );
        }
        return _DomBody(
          controller: controller,
          snap: snap,
          ha: ha,
          actions: actions,
          onAllControls: onAllControls,
          quick: Home.config.quickList,
          salonScenes: Home.config.domSceneList,
        );
      },
    );
  }
}

class _DomBody extends StatefulWidget {
  final DashboardController controller;
  final HomeSnapshot snap;
  final HaReader? ha;
  final HaActions? actions;
  final VoidCallback? onAllControls;
  final List<ControlItem> quick;
  final List<ControlItem> salonScenes;

  const _DomBody({
    required this.controller,
    required this.snap,
    required this.ha,
    required this.actions,
    required this.onAllControls,
    required this.quick,
    required this.salonScenes,
  });

  @override
  State<_DomBody> createState() => _DomBodyState();
}

class _DomBodyState extends State<_DomBody> {
  String? _activeScene;

  HomeSnapshot get snap => widget.snap;

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final heating = snap.rooms.where((r) => r.heating == LoopState.on).toList();
    // A heating loop: a labelled relay output, or any room whose thermostat reports a state.
    final loops = snap.rooms.where((r) => r.heatingLabel != null || r.heating != LoopState.unknown).length;
    final h = snap.house;
    final warns = snap.warnings;
    final sceneRow = domScenesTitle(widget.salonScenes);

    String num(Reading r, {int d = 1}) =>
        r.value == null ? '—' : r.value!.toStringAsFixed(d).replaceAll('.', I18n.decimal);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TvKpi(
                icon: Icons.cloud_outlined,
                label: tr('Na zewnątrz'),
                value: num(h.outdoor),
                unit: '°C',
                sub: tr('śr. 24 h {num} °C', {'num': num(h.outdoorAvg)}),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: TvKpi(
                icon: Icons.water_drop_outlined,
                label: tr('Ciepła woda'),
                value: num(h.hotWaterStorage, d: 0),
                unit: '°C',
                sub: tr('zasobnik CWU'),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: TvKpi(
                icon: Icons.local_fire_department_outlined,
                label: tr('Obiegi grzeją'),
                value: '${heating.length}',
                unit: '/ $loops',
                sub: heating.isEmpty
                    ? tr('żaden obieg')
                    : heating.map((r) => r.heatingLabel ?? r.name).take(3).join(' · '),
                color: heating.isEmpty ? null : k.heating,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: TvKpi(
                icon: Icons.thermostat_outlined,
                label: tr('Zasilanie obiegu'),
                value: num(h.circuitFlow),
                unit: '°C',
                sub: tr('zadane {num} °C', {'num': num(h.circuitFlowDesired)}),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: TvKpi(
                icon: Icons.warning_amber_rounded,
                label: tr('Ostrzeżenia'),
                value: '${warns.length}',
                sub: warns.isEmpty ? tr('wszystko OK') : tr('czujniki milczą'),
                color: warns.isEmpty ? null : k.warning,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _panel(
                  context,
                  title: tr('Pokoje'),
                  aside: tr('OK — szczegóły pokoju'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _rooms(context)),
                      const SizedBox(height: 10),
                      TvSectionTitle(tr('Szybkie włączniki')),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 72,
                        child: Row(
                          children: [
                            for (var i = 0; i < widget.quick.length; i++) ...[
                              if (i > 0) const SizedBox(width: 12),
                              Expanded(child: _quickRow(widget.quick[i])),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: KTv.section),
              SizedBox(
                width: 520,
                child: Column(
                  children: [
                    Expanded(
                      flex: 5,
                      child: _panel(
                        context,
                        title: tr('Ostrzeżenia'),
                        child: warns.isEmpty
                            ? Text(
                                tr('Brak ostrzeżeń'),
                                style: context.text.bodyMedium?.copyWith(color: k.secondaryLabel),
                              )
                            : ListView.separated(
                                itemCount: warns.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (context, i) => _warn(context, warns[i]),
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Expanded(
                      flex: 6,
                      child: _panel(
                        context,
                        title: sceneRow.title,
                        child: ListView(
                          children: [
                            for (var i = 0; i < widget.salonScenes.length; i++) ...[
                              if (i > 0) const SizedBox(height: 8),
                              TvChip(
                                icon: sceneIcon(sceneRow.labels[i]),
                                label: sceneRow.labels[i],
                                active: widget.salonScenes[i].entityId == _activeScene,
                                height: 52,
                                onPressed: () => _scene(widget.salonScenes[i]),
                              ),
                            ],
                            const SizedBox(height: 8),
                            TvFocusable(
                              height: 52,
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              onPressed: widget.onAllControls,
                              child: Row(
                                children: [
                                  Expanded(child: Text(tr('Wszystkie sterowania'), style: context.text.titleSmall)),
                                  Icon(Icons.chevron_right, size: KTv.icon, color: k.secondaryLabel),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Same look as [TvCard], but allows [Expanded] children (TvCard uses loose Flexible).
  Widget _panel(BuildContext context, {required String title, String? aside, required Widget child}) {
    final k = context.k;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
      decoration: BoxDecoration(
        color: k.card,
        borderRadius: BorderRadius.circular(KTv.radius),
        border: Border.all(color: const Color(0xFF171A1E)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TvSectionTitle(title, aside: aside),
          const SizedBox(height: 12),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _rooms(BuildContext context) {
    return ListView(
      children: [
        for (final floor in snap.floors) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8, top: 2),
            child: Text(
              floor.name.toUpperCase(),
              style: context.text.labelMedium?.copyWith(
                color: context.k.secondaryLabel,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _roomRow(context, snap.rooms.where((r) => r.floorId == floor.id).toList()),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  /// Rooms of one floor, five per row (a house without floors may have ten rooms on one).
  Widget _roomRow(BuildContext context, List<RoomSummary> rooms) {
    const perRow = 5;
    final first = snap.rooms.isEmpty
        ? null
        : snap.rooms.firstWhere((r) => r.floorId == snap.floors.first.id, orElse: () => snap.rooms.first);
    return Column(
      children: [
        for (var start = 0; start < rooms.length; start += perRow) ...[
          if (start > 0) const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = start; i < start + perRow; i++) ...[
                if (i > start) const SizedBox(width: 10),
                Expanded(
                  child: i >= rooms.length
                      ? const SizedBox.shrink()
                      : _RoomTile(
                          room: rooms[i],
                          now: snap.evaluatedAt,
                          autofocus: identical(rooms[i], first),
                          onOpen: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => RoomPage(controller: widget.controller, room: rooms[i]),
                            ),
                          ),
                        ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _quickRow(ControlItem item) {
    final v = controlView(item, widget.ha);
    return TvControlRow(
      icon: controlIcon(item),
      name: item.label,
      state: v.state,
      on: v.on,
      available: v.available,
      height: 72,
      onPressed: () => _toggle(item),
    );
  }

  Widget _warn(BuildContext context, RoomSummary room) {
    final k = context.k;
    final now = snap.evaluatedAt;
    final text = room.heatingOnStaleSensor
        ? tr('Ostatni odczyt {agoPl}, a {loopName} grzeje.', {
            'agoPl': agoPl(room.temperature.at, now),
            'loopName': loopName(room.heatingLabel),
          })
        : tr('Brak świeżych danych ({agoPl}).', {'agoPl': agoPl(room.temperature.at, now)});
    return TvFocusable(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      onPressed: () {},
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: KTv.icon, color: k.warning),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  tr('{name} — czujnik milczy', {'name': room.name}),
                  style: context.text.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  text,
                  style: context.text.bodySmall?.copyWith(color: k.secondaryLabel),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _scene(ControlItem item) async {
    if (widget.actions == null) return _toast(tr('HA niedostępne'));
    try {
      await widget.actions!.activateScene(item.entityId);
      if (mounted) setState(() => _activeScene = item.entityId);
    } catch (e) {
      _toast(e is HaFailure ? e.message : tr('Błąd HA'));
    }
  }

  Future<void> _toggle(ControlItem item) async {
    if (widget.actions == null) return _toast(tr('HA niedostępne'));
    try {
      await widget.actions!.toggle(item.entityId);
    } catch (e) {
      _toast(e is HaFailure ? e.message : tr('Błąd HA'));
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}

class _RoomTile extends StatelessWidget {
  final RoomSummary room;
  final DateTime now;
  final bool autofocus;
  final VoidCallback onOpen;

  const _RoomTile({required this.room, required this.now, required this.autofocus, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final t = room.temperature;
    final fresh = t.quality == Quality.fresh;
    final heating = room.heating == LoopState.on;
    final temp = t.value == null ? '—' : t.value!.toStringAsFixed(1).replaceAll('.', I18n.decimal);

    return TvFocusable(
      autofocus: autofocus,
      height: 108,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      onPressed: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (!fresh) ...[TvDot(k.warning), const SizedBox(width: 6)],
              Expanded(
                child: Text(
                  room.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelLarge?.copyWith(color: fresh ? k.label : k.secondaryLabel),
                ),
              ),
            ],
          ),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: TvValue(
              temp,
              unit: '°C',
              style: context.text.headlineSmall,
              color: fresh ? k.label : k.tertiaryLabel,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              if (fresh) ...[
                // Thermostat-only rooms have no humidity: show nothing instead of „—%”.
                if (room.humidity.value != null) ...[
                  Icon(Icons.water_drop_outlined, size: 12, color: k.tertiaryLabel),
                  const SizedBox(width: 3),
                  Text('${room.humidity.value!.round()}%', style: context.text.labelSmall),
                  const SizedBox(width: 6),
                ],
                Icon(_trendIcon(room.trend), size: 12, color: k.tertiaryLabel),
              ] else
                Flexible(
                  child: Text(
                    agoPl(t.at, now),
                    style: context.text.labelSmall?.copyWith(color: k.warning),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const Spacer(),
              if (heating)
                Icon(Icons.local_fire_department, size: 12, color: room.heatingOnStaleSensor ? k.danger : k.heating),
            ],
          ),
        ],
      ),
    );
  }

  IconData _trendIcon(Trend? t) => switch (t) {
    Trend.rising => Icons.north_east,
    Trend.falling => Icons.south_east,
    Trend.steady => Icons.east,
    null => Icons.remove,
  };
}

/// Title and chip labels for the Dom scenes card. Scenes of one room (`scene.salon_*`) get
/// „Salon · sceny” and lose the repeated room word („Salon Relaks” → „Relaks”).
({String title, List<String> labels}) domScenesTitle(List<ControlItem> scenes) {
  final rooms = {for (final s in scenes) s.entityId.split('.').last.split('_').first};
  if (scenes.isEmpty || rooms.length != 1 || rooms.single.isEmpty) {
    return (title: tr('Sceny'), labels: [for (final s in scenes) s.label]);
  }
  final room = rooms.single[0].toUpperCase() + rooms.single.substring(1);
  String strip(String label) {
    final l = label.trim();
    if (!l.toLowerCase().startsWith('${rooms.single} ')) return l;
    final rest = l.substring(rooms.single.length).replaceFirst(RegExp(r'^[\s·\-]+'), '');
    return rest.isEmpty ? l : rest[0].toUpperCase() + rest.substring(1);
  }

  return (title: tr('{room} · sceny', {'room': room}), labels: [for (final s in scenes) strip(s.label)]);
}
