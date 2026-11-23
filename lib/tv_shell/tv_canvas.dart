import 'package:flutter/material.dart';
import 'package:kassandra_android_tv/shared/shared.dart';

/// Lays the app out on a fixed 1920×1080 canvas and scales it to the screen, so sizes
/// from docs/preview map 1:1 whatever density the TV reports (Sony: 960×540 dp).
class TvCanvas extends StatelessWidget {
  final Widget child;
  const TvCanvas({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ColoredBox(
      color: Colors.black,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: KTv.width,
          height: KTv.height,
          child: MediaQuery(
            data: mq.copyWith(
              size: const Size(KTv.width, KTv.height),
              padding: EdgeInsets.zero,
              viewPadding: EdgeInsets.zero,
              viewInsets: EdgeInsets.zero,
              textScaler: TextScaler.noScaling,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
