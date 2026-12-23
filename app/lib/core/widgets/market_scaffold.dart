import 'package:flutter/material.dart';

import 'living_background.dart';

/// Shared screen shell: navy gradient background, safe area, and a centred
/// column limited to [maxWidth] so layouts stay readable on tablets.
class MarketScaffold extends StatelessWidget {
  const MarketScaffold({
    super.key,
    required this.child,
    this.maxWidth = 640,
    this.tint,
  });

  final Widget child;
  final double maxWidth;

  /// Background glow colour (see [LivingBackground]).
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LivingBackground(
        tint: tint,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
