import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

/// Shared helpers for HA-backed TV panels (Ford · PV · Vaillant).
extension HaPanelReader on HaReader? {
  HaEntity? e(String? id) => id == null ? null : this?.entities[id];

  String text(String? id, {String missing = '—'}) {
    final ent = e(id);
    if (ent == null || !ent.available) return missing;
    return ent.state;
  }

  String num(String? id, {int digits = 0, String missing = '—'}) {
    final ent = e(id);
    if (ent == null || !ent.available) return missing;
    final v = double.tryParse(ent.state);
    if (v == null) return ent.state;
    return v.toStringAsFixed(digits).replaceAll('.', I18n.decimal);
  }

  bool on(String? id) {
    final ent = e(id);
    if (ent == null || !ent.available) return false;
    return const {'on', 'unlocked', 'open', 'home', 'true'}.contains(ent.state.toLowerCase());
  }

  bool available(String? id) {
    final ent = e(id);
    return ent != null && ent.available;
  }
}

Widget haLoadingOr(HaReader? ha, Widget Function(HaReader ha) body) {
  if (ha == null) {
    return Center(child: Text(tr('Home Assistant nie skonfigurowany')));
  }
  return ListenableBuilder(
    listenable: ha,
    builder: (context, _) {
      if (!ha.fresh && ha.entities.isEmpty) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(ha.status, style: context.text.bodyMedium),
            ],
          ),
        );
      }
      return body(ha);
    },
  );
}

/// Compact status chip for secondary facts (charging / plug / doors…).
class TvStatusChip extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final IconData? icon;

  const TvStatusChip({super.key, required this.label, required this.value, this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final t = context.text;
    final c = color ?? k.secondaryLabel;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: k.cardElevated,
        borderRadius: BorderRadius.circular(KTv.radiusSm),
        border: Border.all(color: const Color(0xFF171A1E)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: KTv.icon, color: c), const SizedBox(width: 10)],
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label.toUpperCase(), style: t.labelSmall),
              const SizedBox(height: 4),
              Text(value, style: t.titleMedium?.copyWith(color: c)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Focusable action button for lock / refresh / charge.
class TvActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool autofocus;
  final bool danger;

  const TvActionButton({
    super.key,
    required this.icon,
    required this.label,
    this.onPressed,
    this.autofocus = false,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final color = danger ? k.danger : k.label;
    return TvFocusable(
      autofocus: autofocus,
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      onPressed: onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 22, color: color),
          const SizedBox(width: 12),
          Text(label, style: context.text.titleMedium?.copyWith(color: color)),
        ],
      ),
    );
  }
}
