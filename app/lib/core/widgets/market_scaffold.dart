import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Shared screen shell: navy gradient background, safe area, and a centred
/// column limited to [maxWidth] so layouts stay readable on tablets.
class MarketScaffold extends StatelessWidget {
  const MarketScaffold({
    super.key,
    required this.child,
    this.maxWidth = 640,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[AppColors.navy700, AppColors.navy900],
          ),
        ),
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
