import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/money/money.dart';
import '../foundation/foundation_service.dart';

class IntakeDraftLine {
  IntakeDraftLine({
    required this.key,
    this.item,
    required this.name,
    this.category = '',
    this.photo = '',
    required this.saleUnit,
    required this.purchaseUnit,
    this.quantity = 1000,
    this.goods = 0,
    this.extra = 0,
    this.margin = 2000,
    this.salePrice = 0,
    this.updatePrice = false,
    Set<String>? barcodes,
  }) : barcodes = barcodes ?? {};
  final String key;
  final CatalogItem? item;
  String name, category, photo, saleUnit, purchaseUnit;
  int quantity, goods, extra, margin, salePrice;
  bool updatePrice;
  final Set<String> barcodes;
  factory IntakeDraftLine.existing(CatalogItem item) => IntakeDraftLine(
    key: item.product.id,
    item: item,
    name: item.product.name,
    category: item.category,
    photo: label(item.metadata, 'photo'),
    saleUnit: item.product.unit,
    purchaseUnit: item.product.unit,
    goods: item.product.costMinor,
    salePrice: item.product.priceMinor,
    margin: amount(item.metadata, 'margin'),
    barcodes: {...item.barcodes},
  );
  IntakeDraftLine copy() => IntakeDraftLine(
    key: key,
    item: item,
    name: name,
    category: category,
    photo: photo,
    saleUnit: saleUnit,
    purchaseUnit: purchaseUnit,
    quantity: quantity,
    goods: goods,
    extra: extra,
    margin: margin,
    salePrice: salePrice,
    updatePrice: updatePrice,
    barcodes: {...barcodes},
  );
  void addScan() {
    final next = goods + proportional(goods, 1000, quantity);
    Money(next + extra);
    Money(quantity + 1000);
    goods = next;
    quantity += 1000;
  }

  StockIntakeLine input(FoundationService s) {
    final baseQty = convertMeasure(
      quantity,
      s.unitDefinition(purchaseUnit),
      s.unitDefinition(saleUnit),
    );
    return StockIntakeLine(
      productId: item?.product.id,
      newProduct: item == null
          ? ProductInput(
              name: name,
              category: category,
              barcode: barcodes.firstOrNull ?? '',
              barcodes: barcodes.toList(),
              unit: saleUnit,
              photo: photo,
              costMinor: proportional(goods + extra, 1000, baseQty),
              priceMinor: salePrice,
              margin: margin,
            )
          : null,
      quantity: quantity,
      unit: purchaseUnit,
      goods: goods,
      extra: extra,
      barcodes: barcodes.toList(),
      salePrice: item != null && updatePrice ? salePrice : null,
      expectedRevision: item?.product.revision,
    );
  }
}

class StockIntakeDraft {
  final requestId = const Uuid().v4();
  final lines = <IntakeDraftLine>[];
  String method = 'cash';
  IntakeDraftLine? byCode(String code) =>
      lines.where((l) => l.barcodes.contains(code)).firstOrNull;
  IntakeDraftLine? byProduct(String id) =>
      lines.where((l) => l.item?.product.id == id).firstOrNull;
  int get total => lines.fold(0, (v, l) => v + l.goods + l.extra);
  void include(CatalogItem item, {String? code}) {
    final existing = byProduct(item.product.id);
    if (existing != null) {
      existing.addScan();
      if (code != null) existing.barcodes.add(code);
    } else {
      lines.add(IntakeDraftLine.existing(item)..barcodes.addAll([?code]));
    }
  }
}

final stockIntakeDraftsProvider = Provider(
  (ref) => <String, StockIntakeDraft>{},
);
