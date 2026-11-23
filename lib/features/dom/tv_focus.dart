import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Focusable surface for D-pad / Leanback (OK = ActivateIntent).
class TvFocus extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final bool autofocus;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;

  const TvFocus({
    super.key,
    required this.child,
    this.onPressed,
    this.autofocus = false,
    this.padding = EdgeInsets.zero,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
  });

  @override
  State<TvFocus> createState() => _TvFocusState();
}

class _TvFocusState extends State<TvFocus> {
  bool _focused = false;

  static const _accent = Color(0xFF0A84FF);

  @override
  Widget build(BuildContext context) {
    final border = _focused ? Border.all(color: _accent, width: 3) : Border.all(color: Colors.white12, width: 1);

    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onPressed?.call();
            return null;
          },
        ),
      },
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      child: AnimatedScale(
        scale: _focused ? 1.04 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: Material(
          color: _focused ? const Color(0xFF2C2C2E) : const Color(0xFF1C1C1E),
          borderRadius: widget.borderRadius,
          child: InkWell(
            onTap: widget.onPressed,
            borderRadius: widget.borderRadius,
            child: Container(
              decoration: BoxDecoration(borderRadius: widget.borderRadius, border: border),
              padding: widget.padding,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

IconData roomIcon(String name) => switch (name) {
  'sofa' => Icons.weekend_outlined,
  'door' => Icons.door_front_door_outlined,
  'bath' => Icons.bathtub_outlined,
  'car' => Icons.garage_outlined,
  'bed' => Icons.bed_outlined,
  'desk' => Icons.desktop_windows_outlined,
  _ => Icons.person_outline,
};
