import 'dart:convert';
import 'package:flutter/services.dart';

import '../domain/names_of_allah_model.dart';

class NamesOfAllahService {
  NamesOfAllahService._();
  static final NamesOfAllahService instance = NamesOfAllahService._();

  List<NameOfAllah>? _cachedNames;

  Future<List<NameOfAllah>> getNames() async {
    if (_cachedNames != null) return _cachedNames!;

    final jsonStr = await rootBundle.loadString('assets/data/names_of_allah/names_of_allah.json');
    final List<dynamic> list = jsonDecode(jsonStr);
    _cachedNames = list.map((e) => NameOfAllah.fromJson(e as Map<String, dynamic>)).toList();
    _cachedNames!.sort((a, b) => a.id.compareTo(b.id));
    return _cachedNames!;
  }
}
