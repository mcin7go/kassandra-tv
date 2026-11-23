import 'package:flutter/material.dart';

/// Semantic colours modelled on Apple's system palette. The only place in the
/// app where raw colour values are allowed.
@immutable
class KColors extends ThemeExtension<KColors> {
  final Color background; // systemGroupedBackground
  final Color card; // secondarySystemGroupedBackground
  final Color cardElevated;
  final Color separator;
  final Color label;
  final Color secondaryLabel;
  final Color tertiaryLabel;
  final Color accent;
  final Color ok;
  final Color warning;
  final Color danger;
  final Color neutral;
  final Color heating;
  final double shadowOpacity;

  const KColors({
    required this.background,
    required this.card,
    required this.cardElevated,
    required this.separator,
    required this.label,
    required this.secondaryLabel,
    required this.tertiaryLabel,
    required this.accent,
    required this.ok,
    required this.warning,
    required this.danger,
    required this.neutral,
    required this.heating,
    required this.shadowOpacity,
  });

  static const light = KColors(
    background: Color(0xFFF2F2F7),
    card: Color(0xFFFFFFFF),
    cardElevated: Color(0xFFFFFFFF),
    separator: Color(0x4A3C3C43),
    label: Color(0xFF000000),
    secondaryLabel: Color(0x993C3C43),
    tertiaryLabel: Color(0x4D3C3C43),
    accent: Color(0xFF007AFF),
    ok: Color(0xFF34C759),
    warning: Color(0xFFFF9500),
    danger: Color(0xFFFF3B30),
    neutral: Color(0xFF8E8E93),
    heating: Color(0xFFFF6B35),
    shadowOpacity: 0.06,
  );

  static const dark = KColors(
    background: Color(0xFF000000),
    card: Color(0xFF1C1C1E),
    cardElevated: Color(0xFF2C2C2E),
    separator: Color(0x99545458),
    label: Color(0xFFFFFFFF),
    secondaryLabel: Color(0x99EBEBF5),
    tertiaryLabel: Color(0x4DEBEBF5),
    accent: Color(0xFF0A84FF),
    ok: Color(0xFF30D158),
    warning: Color(0xFFFF9F0A),
    danger: Color(0xFFFF453A),
    neutral: Color(0xFF8E8E93),
    heating: Color(0xFFFF7A45),
    shadowOpacity: 0,
  );

  /// Android TV palette (docs/preview/README.md): black, calm, one teal accent.
  static const tv = KColors(
    background: Color(0xFF000000),
    card: Color(0xFF0E1013),
    cardElevated: Color(0xFF15181C),
    separator: Color(0xFF1F2328),
    label: Color(0xFFE8EAED),
    secondaryLabel: Color(0xFF9AA0A6),
    tertiaryLabel: Color(0xFF5F6670),
    accent: Color(0xFF2EC4B6),
    ok: Color(0xFF3CCF8E),
    warning: Color(0xFFF5A524),
    danger: Color(0xFFF0524F),
    neutral: Color(0xFF5F6670),
    heating: Color(0xFFFF7A45),
    shadowOpacity: 0,
  );

  /// Room temperature → colour (cold blue … comfortable green … warm orange … hot red).
  Color temperature(double? celsius) {
    if (celsius == null) return neutral;
    const stops = <(double, Color)>[
      (10, Color(0xFF5AC8FA)),
      (17, Color(0xFF64D2FF)),
      (19.5, Color(0xFF30B0C7)),
      (21, Color(0xFF34C759)),
      (23.5, Color(0xFFFFB340)),
      (26, Color(0xFFFF6B35)),
      (30, Color(0xFFFF3B30)),
    ];
    if (celsius <= stops.first.$1) return stops.first.$2;
    for (var i = 1; i < stops.length; i++) {
      if (celsius <= stops[i].$1) {
        final (t0, c0) = stops[i - 1];
        final (t1, c1) = stops[i];
        return Color.lerp(c0, c1, (celsius - t0) / (t1 - t0))!;
      }
    }
    return stops.last.$2;
  }

  @override
  KColors copyWith() => this;

  @override
  KColors lerp(ThemeExtension<KColors>? other, double t) => other is KColors && t >= 0.5 ? other : this;
}

class KSpace {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 20.0;
  static const xxl = 28.0;
}

class KRadius {
  static const card = 18.0;
  static const tile = 20.0;
  static const pill = 100.0;
}

extension KContext on BuildContext {
  KColors get k => Theme.of(this).extension<KColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
}
