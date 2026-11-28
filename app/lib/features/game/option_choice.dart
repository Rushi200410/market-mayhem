import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// A label with a row of choice chips (one can be selected).
class OptionChoice<T> extends StatelessWidget {
  const OptionChoice({
    required this.label,
    required this.values,
    required this.selected,
    required this.onSelected,
    this.format,
  });

  final String label;
  final List<T> values;
  final T selected;
  final ValueChanged<T> onSelected;
  final String Function(T)? format;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label,
              style: const TextStyle(
                  color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final T v in values)
                ChoiceChip(
                  label: Text(format == null ? '$v' : format!(v)),
                  selected: v == selected,
                  onSelected: (_) => onSelected(v),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
