import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

/// One top-level tab of the shell.
class TvTab {
  final String label;
  final WidgetBuilder builder;

  /// Remote-key hints shown in the footer, e.g. `('OK', 'otwórz / włącz')`.
  final List<(String, String)> hints;

  /// Optional quiet note on the right of the footer.
  final WidgetBuilder? note;

  const TvTab({required this.label, required this.builder, this.hints = const [], this.note});
}

/// App frame from docs/preview: brand · tabs · HA status · clock, the active tab's page
/// and a key-hint footer. Focusing a tab opens it; Back from a page returns to the tabs,
/// Back on the tabs asks once („Naciśnij Wstecz ponownie…”) and the second Back leaves the app.
class TvShell extends StatefulWidget {
  final List<TvTab> tabs;
  final HaReader? ha;
  final int initialTab;
  final DateTime Function()? clock;

  /// Optional header item before the HA status (e.g. outdoor temperature).
  final WidgetBuilder? trailing;

  const TvShell({super.key, required this.tabs, this.ha, this.initialTab = 0, this.clock, this.trailing});

  @override
  State<TvShell> createState() => TvShellState();
}

class TvShellState extends State<TvShell> {
  late int _index = widget.initialTab;
  late final List<FocusNode> _tabNodes = [for (final t in widget.tabs) FocusNode(debugLabel: 'tab ${t.label}')];
  Timer? _tick;

  /// Back on the tabs arms the exit; a second Back within [exitWindow] closes the app.
  static const exitWindow = Duration(seconds: 3);
  bool _exitArmed = false;
  Timer? _exitTimer;

  /// One remote press can arrive twice (key event, then the system back). Ignore the echo.
  bool _echo = false;
  Timer? _echoTimer;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    _exitTimer?.cancel();
    _echoTimer?.cancel();
    for (final n in _tabNodes) {
      n.dispose();
    }
    super.dispose();
  }

  /// Dom → „Wszystkie sterowania” (and similar deep-links).
  /// Label of the open tab (kept when the app rebuilds the shell with another tab set).
  String get currentLabel => widget.tabs[_index].label;

  void goToLabel(String label) => goTo(widget.tabs.indexWhere((t) => t.label == label));

  void goTo(int index) {
    if (index < 0 || index >= widget.tabs.length) return;
    setState(() => _index = index);
    _tabNodes[index].requestFocus();
  }

  bool get _onTabs => _tabNodes.any((n) => n.hasFocus);

  void _back() {
    if (_echo) return;
    _echo = true;
    _echoTimer?.cancel();
    _echoTimer = Timer(const Duration(milliseconds: 400), () => _echo = false);

    if (!_onTabs) {
      _tabNodes[_index].requestFocus();
      return;
    }
    if (_exitArmed) {
      SystemNavigator.pop();
      return;
    }
    setState(() => _exitArmed = true);
    _exitTimer?.cancel();
    _exitTimer = Timer(exitWindow, () {
      if (mounted) setState(() => _exitArmed = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tab = widget.tabs[_index];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _back,
          const SingleActivator(LogicalKeyboardKey.goBack): _back,
        },
        child: Scaffold(
          backgroundColor: context.k.background,
          body: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: KTv.safeX, vertical: KTv.safeY),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FocusTraversalGroup(child: _header(context)),
                    const SizedBox(height: KTv.section),
                    Expanded(
                      child: FocusTraversalGroup(
                        child: KeyedSubtree(key: ValueKey(_index), child: tab.builder(context)),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _footer(context, tab),
                  ],
                ),
              ),
              if (_exitArmed)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: KTv.safeY + 56,
                  child: Center(child: _ExitToast()),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final k = context.k;
    final t = context.text;
    final now = (widget.clock ?? DateTime.now)();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return SizedBox(
      height: 64,
      child: Row(
        children: [
          TvDot(k.accent),
          const SizedBox(width: 12),
          Text('Kassandra', style: t.titleLarge),
          const SizedBox(width: 48),
          for (var i = 0; i < widget.tabs.length; i++) ...[
            _TabPill(
              label: widget.tabs[i].label,
              active: i == _index,
              focusNode: _tabNodes[i],
              onFocused: () {
                if (_index != i) setState(() => _index = i);
              },
            ),
            const SizedBox(width: 8),
          ],
          const Spacer(),
          if (widget.trailing != null) ...[widget.trailing!(context), const SizedBox(width: 28)],
          _HaStatus(ha: widget.ha),
          const SizedBox(width: 28),
          Text('$hh:$mm', style: t.headlineSmall),
        ],
      ),
    );
  }

  Widget _footer(BuildContext context, TvTab tab) {
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          for (final (key, text) in tab.hints) ...[TvKeyHint(key, text), const SizedBox(width: 36)],
          const Spacer(),
          if (tab.note != null) tab.note!(context),
        ],
      ),
    );
  }
}

class _TabPill extends StatefulWidget {
  final String label;
  final bool active;
  final FocusNode focusNode;
  final VoidCallback onFocused;
  const _TabPill({required this.label, required this.active, required this.focusNode, required this.onFocused});

  @override
  State<_TabPill> createState() => _TabPillState();
}

class _TabPillState extends State<_TabPill> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Focus(
      focusNode: widget.focusNode,
      onFocusChange: (v) {
        setState(() => _focused = v);
        if (v) widget.onFocused();
      },
      child: GestureDetector(
        onTap: widget.focusNode.requestFocus,
        child: AnimatedScale(
          scale: _focused ? KTv.focusScale : 1,
          duration: KTv.focusDuration,
          child: AnimatedContainer(
            duration: KTv.focusDuration,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: widget.active ? k.cardElevated : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _focused ? k.accent : Colors.transparent, width: 2),
              boxShadow: _focused ? [BoxShadow(color: k.accent.withValues(alpha: 0.18), spreadRadius: 4)] : const [],
            ),
            child: Text(
              widget.label,
              style: context.text.titleMedium?.copyWith(color: widget.active || _focused ? k.label : k.secondaryLabel),
            ),
          ),
        ),
      ),
    );
  }
}

class _HaStatus extends StatelessWidget {
  final HaReader? ha;
  const _HaStatus({required this.ha});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final reader = ha;
    Widget row(Color dot, String text) => Row(
      children: [
        TvDot(dot),
        const SizedBox(width: 8),
        Text(text, style: context.text.bodyMedium),
      ],
    );
    if (reader == null) return row(k.neutral, tr('Home Assistant nie skonfigurowany'));
    return ListenableBuilder(
      listenable: reader,
      builder: (context, _) =>
          reader.fresh ? row(k.ok, 'Home Assistant') : row(k.warning, 'Home Assistant · ${reader.status}'),
    );
  }
}

class _ExitToast extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      decoration: BoxDecoration(
        color: k.cardElevated,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: k.separator),
      ),
      child: Text(tr('Naciśnij Wstecz ponownie, aby zamknąć Kassandrę'), style: context.text.titleMedium),
    );
  }
}
