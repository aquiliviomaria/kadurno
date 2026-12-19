import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Unfinished carts belong to one person and establishment for this app session.
class SaleDraft {
  final quantities = <String, int>{};
  final prices = <String, int>{};
}

final saleDraftsProvider = Provider<Map<String, SaleDraft>>((ref) => {});
