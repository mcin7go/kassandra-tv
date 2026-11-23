import 'package:flutter/cupertino.dart';

import '../i18n/i18n.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

const tabular = [FontFeature.tabularFigures()];

/// Page with an iOS-style large title that collapses on scroll, pull-to-refresh.
class KPage extends StatelessWidget {
  final String title;
  final List<Widget> slivers;
  final Future<void> Function()? onRefresh;
  final List<Widget> actions;
  const KPage({super.key, required this.title, required this.slivers, this.onRefresh, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    final scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        SliverAppBar.large(
          title: Text(title),
          actions: [
            ...actions,
            const SizedBox(width: KSpace.s),
          ],
        ),
        ...slivers,
        const SliverToBoxAdapter(child: SizedBox(height: KSpace.xxl)),
      ],
    );
    if (onRefresh == null) return scroll;
    return RefreshIndicator.adaptive(
      onRefresh: () async {
        HapticFeedback.lightImpact();
        await onRefresh!();
      },
      child: scroll,
    );
  }
}

/// Rounded surface. Subtle shadow in light mode only.
class KCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  const KCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(KSpace.l),
    this.onTap,
    this.radius = KRadius.card,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final body = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? k.card,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: k.shadowOpacity == 0
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: k.shadowOpacity),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: child,
    );
    if (onTap == null) return body;
    return _Pressable(onTap: onTap!, child: body);
  }
}

class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _Pressable({required this.child, required this.onTap});
  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => setState(() => down = true),
    onTapCancel: () => setState(() => down = false),
    onTapUp: (_) => setState(() => down = false),
    onTap: () {
      HapticFeedback.selectionClick();
      widget.onTap();
    },
    child: AnimatedScale(
      scale: down ? 0.97 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}

/// Grouped-section header ("PARTER").
class KSectionHeader extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const KSectionHeader(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(KSpace.xl, KSpace.xl, KSpace.xl, KSpace.s),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: context.text.labelMedium?.copyWith(color: context.k.secondaryLabel, letterSpacing: 0.4),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

enum KStatus { ok, stale, offline, unknown, heating }

/// Small rounded status label.
class KPill extends StatelessWidget {
  final String label;
  final KStatus status;
  final IconData? icon;
  const KPill(this.label, {super.key, required this.status, this.icon});

  static Color colorOf(BuildContext context, KStatus s) => switch (s) {
    KStatus.ok => context.k.ok,
    KStatus.stale => context.k.warning,
    KStatus.offline => context.k.danger,
    KStatus.unknown => context.k.neutral,
    KStatus.heating => context.k.heating,
  };

  @override
  Widget build(BuildContext context) {
    final c = colorOf(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: KSpace.s, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(KRadius.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 12, color: c), const SizedBox(width: 3)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(color: c, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

enum Trend { rising, falling, steady }

class KTrend extends StatelessWidget {
  final Trend? trend;
  final double size;
  const KTrend(this.trend, {super.key, this.size = 14});
  @override
  Widget build(BuildContext context) {
    if (trend == null) return const SizedBox.shrink();
    final (icon, label) = switch (trend!) {
      Trend.rising => (CupertinoIcons.arrow_up_right, tr('rośnie')),
      Trend.falling => (CupertinoIcons.arrow_down_right, 'spada'),
      Trend.steady => (CupertinoIcons.arrow_right, 'stabilna'),
    };
    return Semantics(
      label: 'Temperatura $label',
      child: Icon(icon, size: size, color: context.k.secondaryLabel),
    );
  }
}

/// Big number with unit, tabular figures.
class KValue extends StatelessWidget {
  final double? value;
  final String unit;
  final TextStyle? style;
  final int decimals;
  final Color? color;
  const KValue(this.value, {super.key, this.unit = '°', this.style, this.decimals = 1, this.color});
  @override
  Widget build(BuildContext context) {
    final base = (style ?? context.text.headlineLarge)!.copyWith(fontFeatures: tabular, color: color);
    if (value == null) return Text('—', style: base.copyWith(color: context.k.tertiaryLabel));
    final text = value!.toStringAsFixed(decimals).replaceAll('.', I18n.decimal);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text),
          TextSpan(
            text: unit,
            style: base.copyWith(
              fontSize: (base.fontSize ?? 34) * 0.55,
              fontWeight: FontWeight.w400,
              color: color ?? context.k.secondaryLabel,
            ),
          ),
        ],
      ),
      style: base,
    );
  }
}

/// Compact label/value metric used in header strips and boiler card.
class KMetric extends StatelessWidget {
  final IconData icon;
  final String label;
  final double? value;
  final String unit;
  final Color? iconColor;
  final String? caption;
  final int decimals;
  const KMetric({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.unit = '°',
    this.iconColor,
    this.caption,
    this.decimals = 1,
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        children: [
          Icon(icon, size: 15, color: iconColor ?? context.k.secondaryLabel),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelMedium?.copyWith(color: context.k.secondaryLabel),
            ),
          ),
        ],
      ),
      const SizedBox(height: KSpace.xs),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: KValue(
          value,
          unit: unit,
          decimals: decimals,
          style: context.text.headlineMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      if (caption != null) Text(caption!, style: context.text.labelSmall?.copyWith(color: context.k.tertiaryLabel)),
    ],
  );
}

/// iOS-style segmented control.
class KSegmented<T extends Object> extends StatelessWidget {
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  const KSegmented({super.key, required this.options, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: CupertinoSlidingSegmentedControl<T>(
      groupValue: value,
      backgroundColor: context.k.separator.withValues(alpha: 0.25),
      thumbColor: context.k.cardElevated,
      onValueChanged: (v) {
        if (v != null) {
          HapticFeedback.selectionClick();
          onChanged(v);
        }
      },
      children: {
        for (final e in options.entries)
          e.key: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(e.value, style: context.text.labelMedium?.copyWith(color: context.k.label)),
          ),
      },
    ),
  );
}

/// Inline notice (warning / info) row.
class KNotice extends StatelessWidget {
  final IconData icon;
  final String text;
  final KStatus status;
  const KNotice({super.key, required this.icon, required this.text, this.status = KStatus.stale});
  @override
  Widget build(BuildContext context) {
    final c = KPill.colorOf(context, status);
    return Container(
      padding: const EdgeInsets.all(KSpace.m),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: c),
          const SizedBox(width: KSpace.s),
          Expanded(
            child: Text(text, style: context.text.bodySmall?.copyWith(color: context.k.label)),
          ),
        ],
      ),
    );
  }
}

String agoPl(DateTime? t, DateTime now) {
  if (t == null) return tr('brak danych');
  final d = now.difference(t);
  if (d.inSeconds < 60) return tr('przed chwilą');
  if (d.inMinutes < 60) return tr('{inMinutes} min temu', {'inMinutes': d.inMinutes});
  if (d.inHours < 48) return tr('{inHours} h temu', {'inHours': d.inHours});
  if (d.inDays < 60) return tr('{inDays} dni temu', {'inDays': d.inDays});
  return tr('{x0} mies. temu', {'x0': (d.inDays / 30).floor()});
}
