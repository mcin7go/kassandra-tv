import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

import '../dom/tv_focus.dart';

/// Pokój — room details for the TV.
class RoomPage extends StatelessWidget {
  final DashboardController controller;
  final RoomSummary room;
  const RoomPage({super.key, required this.controller, required this.room});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final now = controller.clock();
    final t = room.temperature;
    final fresh = t.quality == Quality.fresh;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop(),
        const SingleActivator(LogicalKeyboardKey.goBack): () => Navigator.of(context).maybePop(),
        const SingleActivator(LogicalKeyboardKey.browserBack): () => Navigator.of(context).maybePop(),
      },
      child: Scaffold(
        backgroundColor: k.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(48, 28, 48, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    TvFocus(
                      autofocus: true,
                      onPressed: () => Navigator.of(context).maybePop(),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      borderRadius: BorderRadius.circular(12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.arrow_back, color: k.label, size: 20),
                          const SizedBox(width: 8),
                          Text(tr('Wróć'), style: context.text.titleMedium),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Text(room.name, style: context.text.headlineLarge),
                    const Spacer(),
                    if (room.heating == LoopState.on)
                      Row(
                        children: [
                          Icon(Icons.local_fire_department, color: k.heating, size: 18),
                          const SizedBox(width: 8),
                          Text(tr('Grzeje'), style: context.text.titleLarge?.copyWith(color: k.heating)),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 28),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      tempPl(t.value, decimals: 1),
                      style: context.text.displayLarge?.copyWith(
                        fontWeight: FontWeight.w200,
                        color: fresh ? k.label : k.tertiaryLabel,
                        height: 1,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Icon(_trendIcon(room.trend), size: 22, color: k.secondaryLabel),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  fresh
                      ? tr('Wilgotność {humidity}% · {ago}', {
                          'humidity': room.humidity.value?.round() ?? '—',
                          'ago': agoPl(t.at, now),
                        })
                      : t.at == null
                      ? tr('Brak odczytu od startu obserwacji')
                      : tr('Ostatni odczyt {agoPl}', {'agoPl': agoPl(t.at, now)}),
                  style: context.text.titleLarge?.copyWith(color: k.secondaryLabel),
                ),
                if (!fresh) ...[
                  const SizedBox(height: 20),
                  _Notice(
                    danger: room.heatingOnStaleSensor,
                    text: room.heatingOnStaleSensor
                        ? tr('Czujnik nie nadaje, a {loopName} grzeje. Warto wymienić baterię.', {
                            'loopName': loopName(room.heatingLabel),
                          })
                        : tr('Czujnik nie nadaje — wartość powyżej może być nieaktualna.'),
                  ),
                ],
                const SizedBox(height: 36),
                Row(
                  children: [
                    _StatCard(
                      icon: Icons.arrow_downward,
                      label: tr('Min 24 h'),
                      value: tempPl(room.min24),
                      autofocus: false,
                    ),
                    const SizedBox(width: 16),
                    _StatCard(icon: Icons.arrow_upward, label: tr('Max 24 h'), value: tempPl(room.max24)),
                    const SizedBox(width: 16),
                    _StatCard(
                      icon: Icons.local_fire_department_outlined,
                      label: tr('Ogrzewanie 24 h'),
                      value:
                          '${room.heatingHours24.toStringAsFixed(1).replaceAll('.', I18n.decimal)} h'
                          '${room.heatingLabel != null ? ' · ${room.heatingLabel}' : ''}',
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  tr('OK / wstecz na pilocie wraca do Domu'),
                  style: context.text.labelMedium?.copyWith(color: k.tertiaryLabel),
                ),
              ],
            ),
          ),
        ),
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

class _Notice extends StatelessWidget {
  final bool danger;
  final String text;
  const _Notice({required this.danger, required this.text});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final c = danger ? k.danger : k.warning;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c),
      ),
      child: Row(
        children: [
          Icon(danger ? Icons.local_fire_department : Icons.battery_alert, color: c, size: 18),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: context.text.bodyLarge)),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool autofocus;
  const _StatCard({required this.icon, required this.label, required this.value, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Expanded(
      child: TvFocus(
        autofocus: autofocus,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: k.accent, size: 18),
            const SizedBox(height: 10),
            Text(label, style: context.text.labelMedium?.copyWith(color: k.secondaryLabel)),
            const SizedBox(height: 4),
            Text(value, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
