part of '../foundation/foundation_service.dart';

extension ContactHistory on FoundationService {
  Future<List<BusinessRecord>> contactActivity([
    String? contact,
  ]) => _serial(() async {
    await _require(null);
    final rows = await _rows(
      "SELECT * FROM business_records WHERE business_id=? AND kind IN ('sale','flock_event','debt','debt_payment') ORDER BY created_at DESC",
      [business!.id],
    );
    final records = rows
        .map(BusinessRecord.from)
        .where(
          (r) =>
              r.storeId == selectedEstablishmentId && r.data['deleted'] != true,
        )
        .toList();
    final sales = records.where(
      (r) =>
          r.kind == 'sale' ||
          r.kind == 'flock_event' &&
              r.text('kind') == 'sale' &&
              can(Capability.poultry),
    );
    final allowedSources = sales.map((r) => r.id).toSet();
    final debts = records.where(
      (r) =>
          r.kind == 'debt' &&
          (can(Capability.finance) ||
              allowedSources.contains(r.text('source'))),
    );
    final allowedDebts = debts
        .where((r) => contact == null || r.text('contact') == contact)
        .map((r) => r.id)
        .toSet();
    return [
      ...sales.where((r) => contact == null || r.text('contact') == contact),
      ...debts.where((r) => allowedDebts.contains(r.id)),
      ...records.where(
        (r) =>
            r.kind == 'debt_payment' && allowedDebts.contains(r.text('debt')),
      ),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  });
}
