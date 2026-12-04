import 'package:flutter/material.dart';
import '../config/theme.dart';

// Holds the text fields of one typed value (name, value, unit)
class TestValueInputController {
  final name = TextEditingController();
  final value = TextEditingController();
  final unit = TextEditingController();

  // name and value are required, unit is optional
  bool get isFilled =>
      name.text.trim().isNotEmpty && value.text.trim().isNotEmpty;

  // true when the user started filling the row but didn't finish
  bool get isPartlyFilled =>
      !isFilled &&
      (name.text.trim().isNotEmpty ||
          value.text.trim().isNotEmpty ||
          unit.text.trim().isNotEmpty);

  void dispose() {
    name.dispose();
    value.dispose();
    unit.dispose();
  }
}

// Card with the inputs for one test value
class TestValueCard extends StatelessWidget {
  final int index;
  final TestValueInputController row;
  final VoidCallback? onRemove;

  const TestValueCard(
      {super.key, required this.index, required this.row, this.onRemove});

  @override
  Widget build(BuildContext context) {
    const dense = InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10));
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Tw.gray200),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                  child: Text('Value ${index + 1}',
                      style: const TextStyle(fontSize: 14, color: Tw.muted))),
              // delete button only shows when there is more than one row
              if (onRemove != null)
                IconButton(
                    onPressed: onRemove,
                    tooltip: 'Remove value',
                    icon: const Icon(Icons.delete_outline, color: Tw.red500)),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: row.name,
            decoration:
                dense.copyWith(hintText: 'Parameter name (e.g., Hemoglobin)'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                  child: TextField(
                      controller: row.value,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true, signed: true),
                      decoration: dense.copyWith(hintText: 'Value'))),
              const SizedBox(width: 8),
              Expanded(
                  child: TextField(
                      controller: row.unit,
                      decoration: dense.copyWith(hintText: 'Unit'))),
            ],
          ),
        ],
      ),
    );
  }
}
