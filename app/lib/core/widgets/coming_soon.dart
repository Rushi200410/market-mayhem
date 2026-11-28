import 'package:flutter/material.dart';

/// Shows a short message for features that are planned but not built yet.
void showComingSoon(BuildContext context, String feature) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text('$feature is coming in a later phase.')),
    );
}
