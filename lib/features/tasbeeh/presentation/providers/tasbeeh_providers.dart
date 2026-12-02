import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Current count for the selected dhikr.
final tasbeehCountProvider = StateProvider<int>((ref) => 0);

/// Index into adhkarList for the selected dhikr.
final tasbeehSelectedProvider = StateProvider<int>((ref) => 0);
