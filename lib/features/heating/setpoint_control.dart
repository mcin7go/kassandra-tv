import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

/// Highest setpoint the TV may send (kids use the remote). The thermostat's own limits still apply.
double get kTvSetpointMax => Home.config.setpointMax;

/// One remote press changes the setpoint by this much.
const kTvSetpointStep = 0.5;

/// Room thermostat (HA `climate.*`) as the heating tab needs it.
class Thermostat {
  final String entityId;
  final double? target;
  final double min, max;
  final bool available;
  final bool off;
  const Thermostat(this.entityId, {this.target, this.min = 15, this.max = 25, this.available = true, this.off = false});

  /// Upper limit for the TV: thermostat max, but never above [kTvSetpointMax].
  double get tvMax => max < kTvSetpointMax ? max : kTvSetpointMax;

  static Thermostat? fromHa(HaReader? ha, String? entityId) {
    if (ha == null || entityId == null) return null;
    final e = ha.entities[entityId];
    if (e == null) return null;
    double? n(String k) => (e.attributes[k] as num?)?.toDouble();
    return Thermostat(
      entityId,
      target: n('temperature'),
      min: n('min_temp') ?? 15,
      max: n('max_temp') ?? 25,
      available: e.available,
      off: e.state == 'off',
    );
  }
}

/// Next setpoint after one press: snaps to the 0.5 °C grid (23.6 → 24.0 up, 23.5 down),
/// clamped to [Thermostat.min, Thermostat.tvMax].
double nextSetpoint(double current, int direction, Thermostat t) {
  final steps = current / kTvSetpointStep;
  final grid = direction > 0 ? (steps + 1e-6).floor() + 1 : (steps - 1e-6).ceil() - 1;
  final v = grid * kTvSetpointStep;
  // Only the direction of the press is limited: lowering from above the TV max always works.
  if (direction > 0 && v > t.tvMax) return current > t.tvMax ? current : t.tvMax;
  if (direction < 0 && v < t.min) return current < t.min ? current : t.min;
  return v;
}

/// − 22,5 °C + for the selected room. Presses are collected and sent once the remote is
/// idle for [debounce], so five quick presses are one HA call.
class SetpointControl extends StatefulWidget {
  final Thermostat thermostat;
  final Future<void> Function(String entityId, double value) onSet;
  final Duration debounce;

  const SetpointControl({
    super.key,
    required this.thermostat,
    required this.onSet,
    this.debounce = const Duration(milliseconds: 1200),
  });

  @override
  State<SetpointControl> createState() => _SetpointControlState();
}

class _SetpointControlState extends State<SetpointControl> {
  double? _pending;
  Timer? _timer;
  String? _status;
  bool _error = false;
  bool _sending = false;

  Thermostat get t => widget.thermostat;

  @override
  void didUpdateWidget(SetpointControl old) {
    super.didUpdateWidget(old);
    // HA confirmed the new setpoint → show HA's value again.
    final p = _pending;
    if (!_sending && _timer == null && p != null && t.target != null && (t.target! - p).abs() < 0.05) {
      _pending = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _press(int dir) {
    final from = _pending ?? t.target;
    if (from == null || !t.available) return;
    final v = nextSetpoint(from, dir, t);
    setState(() {
      _pending = v;
      _error = false;
      _status = dir > 0 && v >= t.tvMax && from >= t.tvMax
          ? tr('Na TV najwyżej {_fmt} °C', {'_fmt': _fmt(t.tvMax)})
          : null;
    });
    _timer?.cancel();
    _timer = Timer(widget.debounce, _send);
  }

  Future<void> _send() async {
    _timer = null;
    final v = _pending;
    if (v == null || (t.target != null && (t.target! - v).abs() < 0.05)) {
      setState(() => _pending = null);
      return;
    }
    setState(() {
      _sending = true;
      _status = tr('Wysyłanie…');
    });
    try {
      await widget.onSet(t.entityId, v);
      if (mounted) setState(() => _status = tr('Ustawiono {_fmt} °C', {'_fmt': _fmt(v)}));
    } on HaFailure catch (e) {
      if (mounted) {
        setState(() {
          _status = e.message;
          _error = true;
          _pending = null;
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final tx = context.text;
    final shown = _pending ?? t.target;
    final can = t.available && shown != null;
    final note =
        _status ??
        (!t.available
            ? tr('Termostat niedostępny')
            : t.off
            ? tr('Termostat wyłączony')
            : tr('zakres {_fmt}–{x0} °C', {'_fmt': _fmt(t.min), 'x0': _fmt(t.tvMax)}));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(tr('Ustaw temperaturę'), style: tx.labelMedium),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StepButton(icon: Icons.remove, enabled: can && shown > t.min, onPressed: () => _press(-1)),
            SizedBox(
              width: 170,
              child: Text(
                shown == null ? '—' : '${_fmt(shown)} °C',
                textAlign: TextAlign.center,
                style: tx.displaySmall?.copyWith(color: _pending != null ? k.heating : KTv.cool),
              ),
            ),
            _StepButton(icon: Icons.add, enabled: can && shown < t.tvMax, onPressed: () => _press(1)),
          ],
        ),
        const SizedBox(height: 8),
        Text(note, style: tx.labelMedium?.copyWith(color: _error ? k.danger : null)),
      ],
    );
  }
}

String _fmt(double v) => v.toStringAsFixed(1).replaceAll('.', I18n.decimal);

class _StepButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;
  const _StepButton({required this.icon, required this.enabled, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return TvFocusable(
      radius: 999,
      height: 64,
      color: k.cardElevated,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      // Stays active at the limit: focus does not jump away and the press explains the limit.
      onPressed: onPressed,
      child: Icon(icon, size: 30, color: enabled ? k.label : k.tertiaryLabel),
    );
  }
}
