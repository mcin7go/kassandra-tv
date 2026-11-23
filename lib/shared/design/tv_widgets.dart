import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

/// Geometry of the 10-foot UI, in 1920×1080 canvas pixels (docs/preview/README.md).
class KTv {
  static const width = 1920.0;
  static const height = 1080.0;
  static const safeX = 80.0;
  static const safeY = 44.0;
  static const section = 28.0;
  static const gap = 20.0;
  static const radius = 14.0;
  static const radiusSm = 10.0;
  static const row = 84.0;
  static const chip = 72.0;
  static const icon = 18.0;
  static const focusScale = 1.03;
  static const focusDuration = Duration(milliseconds: 120);

  /// Setpoint / target colour (not part of the phone palette).
  static const cool = Color(0xFF4DA3FF);
  static const switchOff = Color(0xFF2A2F36);
  static const switchKnobOff = Color(0xFF8B929B);
}

/// The one focus treatment for TV: 2 px accent ring + soft glow + scale 1.03.
/// OK / Enter / Select / Space invoke [onPressed]. Background never changes on focus,
/// so on/off state stays readable under the ring.
class TvFocusable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final ValueChanged<bool>? onFocusChange;
  final bool autofocus;
  final FocusNode? focusNode;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final EdgeInsetsGeometry padding;
  final double? height;

  const TvFocusable({
    super.key,
    required this.child,
    this.onPressed,
    this.onFocusChange,
    this.autofocus = false,
    this.focusNode,
    this.radius = KTv.radiusSm,
    this.color,
    this.borderColor,
    this.padding = EdgeInsets.zero,
    this.height,
  });

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  bool _focused = false;
  FocusNode? _own;
  FocusNode get _node => widget.focusNode ?? (_own ??= FocusNode(debugLabel: 'TvFocusable'));

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  static const _shortcuts = {
    SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
  };

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final r = BorderRadius.circular(widget.radius);
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      focusNode: _node,
      shortcuts: _shortcuts,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onPressed?.call();
            return null;
          },
        ),
      },
      onFocusChange: (v) {
        setState(() => _focused = v);
        widget.onFocusChange?.call(v);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _node.requestFocus();
          widget.onPressed?.call();
        },
        child: AnimatedScale(
          scale: _focused ? KTv.focusScale : 1,
          duration: KTv.focusDuration,
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: KTv.focusDuration,
            height: widget.height,
            padding: widget.padding,
            decoration: BoxDecoration(
              color: widget.color ?? k.cardElevated,
              borderRadius: r,
              border: Border.all(
                color: _focused ? k.accent : (widget.borderColor ?? const Color(0xFF171A1E)),
                width: _focused ? 2 : 1,
              ),
              boxShadow: _focused ? [BoxShadow(color: k.accent.withValues(alpha: 0.18), spreadRadius: 4)] : const [],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Section container: black-on-black card with an optional CAPS title and a quiet aside.
class TvCard extends StatelessWidget {
  final String? title;
  final String? aside;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const TvCard({
    super.key,
    this.title,
    this.aside,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(28, 24, 28, 24),
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: k.card,
        borderRadius: BorderRadius.circular(KTv.radius),
        border: Border.all(color: const Color(0xFF171A1E)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[TvSectionTitle(title!, aside: aside), const SizedBox(height: 16)],
          Flexible(fit: FlexFit.loose, child: child),
        ],
      ),
    );
  }
}

class TvSectionTitle extends StatelessWidget {
  final String text;
  final String? aside;
  const TvSectionTitle(this.text, {super.key, this.aside});

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    return Row(
      children: [
        Text(text.toUpperCase(), style: t.labelLarge),
        if (aside != null) ...[const Spacer(), Text(aside!, style: t.labelSmall)],
      ],
    );
  }
}

/// Number + small unit in secondary colour (`22,4 °C`, `3 / 9`).
class TvValue extends StatelessWidget {
  final String value;
  final String? unit;
  final TextStyle? style;
  final Color? color;
  const TvValue(this.value, {super.key, this.unit, this.style, this.color});

  @override
  Widget build(BuildContext context) {
    final base = (style ?? context.text.displayMedium!).copyWith(color: color);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: value, style: base),
          if (unit != null)
            TextSpan(
              text: ' $unit',
              style: base.copyWith(
                fontSize: (base.fontSize ?? 44) * 0.5,
                fontWeight: FontWeight.w400,
                color: context.k.secondaryLabel,
              ),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.clip,
    );
  }
}

/// KPI tile of the Dom strip.
class TvKpi extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? unit;
  final String? sub;
  final Color? color;

  const TvKpi({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.unit,
    this.sub,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final t = context.text;
    return Container(
      height: 128,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      decoration: BoxDecoration(
        color: k.card,
        borderRadius: BorderRadius.circular(KTv.radius),
        border: Border.all(color: const Color(0xFF171A1E)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: KTv.icon, color: color ?? k.secondaryLabel),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: t.labelMedium?.copyWith(color: color ?? k.secondaryLabel),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: TvValue(value, unit: unit, color: color),
          ),
          if (sub != null) ...[
            const SizedBox(height: 4),
            Text(sub!, style: t.labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ],
      ),
    );
  }
}

/// Visual on/off switch (60×32). Not focusable itself — the row around it is.
class TvSwitch extends StatelessWidget {
  final bool on;
  const TvSwitch({super.key, required this.on});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 60,
      height: 32,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: on ? k.accent : KTv.switchOff, borderRadius: BorderRadius.circular(16)),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 150),
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(shape: BoxShape.circle, color: on ? Colors.white : KTv.switchKnobOff),
        ),
      ),
    );
  }
}

/// Switch / light row: icon · name · state · switch. Unavailable rows stay focusable
/// but dimmed, and OK does nothing.
class TvControlRow extends StatelessWidget {
  final IconData icon;
  final String name;
  final String state;
  final bool on;
  final bool available;
  final bool autofocus;
  final double height;
  final VoidCallback? onPressed;

  const TvControlRow({
    super.key,
    required this.icon,
    required this.name,
    required this.state,
    required this.on,
    this.available = true,
    this.autofocus = false,
    this.height = KTv.row,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final t = context.text;
    return Opacity(
      opacity: available ? 1 : 0.45,
      child: TvFocusable(
        autofocus: autofocus,
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        onPressed: available ? onPressed : null,
        child: Row(
          children: [
            Icon(icon, size: KTv.icon, color: on ? k.accent : k.secondaryLabel),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 3),
                  Text(
                    state,
                    style: t.bodySmall?.copyWith(color: on ? k.secondaryLabel : k.tertiaryLabel),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            TvSwitch(on: on && available),
          ],
        ),
      ),
    );
  }
}

/// Scene chip; [active] = accent outline + tint + "aktywna".
class TvChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final bool autofocus;
  final double height;
  final VoidCallback? onPressed;

  const TvChip({
    super.key,
    required this.icon,
    required this.label,
    this.active = false,
    this.autofocus = false,
    this.height = KTv.chip,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final t = context.text;
    return TvFocusable(
      autofocus: autofocus,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      color: active ? k.accent.withValues(alpha: 0.14) : null,
      borderColor: active ? k.accent.withValues(alpha: 0.45) : null,
      onPressed: onPressed,
      child: Row(
        children: [
          Icon(icon, size: KTv.icon, color: active ? k.accent : k.secondaryLabel),
          const SizedBox(width: 14),
          Expanded(
            child: Text(label, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (active) Text('aktywna', style: t.labelMedium?.copyWith(color: k.accent, fontSize: 16)),
        ],
      ),
    );
  }
}

/// Small status dot (8 px).
class TvDot extends StatelessWidget {
  final Color color;
  const TvDot(this.color, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// Pill badge, e.g. "Grzeje · obieg B3".
class TvBadge extends StatelessWidget {
  final IconData? icon;
  final String text;
  final Color color;
  const TvBadge({super.key, this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(18)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16, color: color), const SizedBox(width: 8)],
          Text(text, style: context.text.labelMedium?.copyWith(color: color)),
        ],
      ),
    );
  }
}

/// Footer hint: `[OK] otwórz / włącz`.
class TvKeyHint extends StatelessWidget {
  final String keyLabel;
  final String text;
  const TvKeyHint(this.keyLabel, this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: k.separator),
          ),
          child: Text(keyLabel, style: context.text.labelSmall?.copyWith(color: k.secondaryLabel, fontSize: 14)),
        ),
        const SizedBox(width: 8),
        Text(text, style: context.text.labelSmall),
      ],
    );
  }
}
