part of '../foundation/foundation_service.dart';

extension MediaOperations on FoundationService {
  Future<List<(String, String)>> photoReferences({String module = ''}) =>
      _serial(() async {
        await _require(null);
        final records = (await _rows(
          "SELECT * FROM business_records WHERE business_id=? AND kind IN ('product_meta','flock','resource','flock_photo') ORDER BY updated_at DESC",
          [business!.id],
        )).map(BusinessRecord.from);
        final result = <(String, String)>[], seen = <String>{};
        for (final r in records) {
          if (module == 'shop' && r.kind != 'product_meta') continue;
          if (module == 'poultry' && r.kind == 'product_meta') continue;
          if (r.kind != 'product_meta' && !can(Capability.poultry)) continue;
          final photo = r.text('photo');
          if (photo.isEmpty || !seen.add(photo)) continue;
          final name = r.kind == 'product_meta'
              ? (await _product(r.text('product'))).name
              : r.kind == 'flock_photo'
              ? (await _recordById(r.text('flock'), 'flock')).text('name')
              : r.text('name');
          result.add((name, photo));
          if (result.length >= 100) break;
        }
        return result;
      });
}
