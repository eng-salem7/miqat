class Dhikr {
  const Dhikr({required this.label, required this.text, required this.target});

  /// Short name shown in pickers.
  final String label;

  /// Full Arabic text.
  final String text;

  /// Suggested repetition count.
  final int target;
}
