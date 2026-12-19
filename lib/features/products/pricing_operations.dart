part of '../foundation/foundation_service.dart';

/// Reconstruct the same quote for the editor and saved-calculation details.
PricingResult pricingFromInputs(Map<String, dynamic> inputs) {
  final fields = Map<String, dynamic>.from(inputs['fields'] as Map);
  int cash(String key) {
    final text = '${fields[key] ?? '0'}'.trim();
    return Money.parse(text.isEmpty ? '0' : text).minor;
  }

  var total = 0, yieldMilli = 1000;
  if (inputs['mode'] == 'service') {
    final duration = quantity('${fields['duration'] ?? '1'}');
    if (duration <= 0) {
      throw const AppError('A duração deve ser maior que zero.');
    }
    total =
        proportional(cash('hour'), duration, 1000) +
        cash('materials') +
        cash('transport') +
        cash('other') +
        cash('fixed');
  } else {
    final ingredients = inputs['ingredients'] as List;
    if (ingredients.isEmpty) {
      throw const AppError('Adicione pelo menos um ingrediente.');
    }
    total = ingredients.fold<int>(0, (n, i) => n + (i['cost'] as int));
    yieldMilli = quantity('${fields['yield'] ?? '1'}');
    if (yieldMilli <= 0) {
      throw const AppError('O rendimento deve ser maior que zero.');
    }
    final extras = [
      'packaging',
      'energy',
      'transport',
      'labor',
      'fixed',
      'other',
    ].fold<int>(0, (n, k) => n + cash(k));
    total += proportional(extras, yieldMilli, 1000);
  }
  final fees = [
    'tax',
    'payment',
    'commission',
    'platform',
    'fees',
  ].fold<int>(0, (n, k) => n + cash(k));
  return calculatePricing(
    totalCost: total,
    yieldMilli: yieldMilli,
    marginBps: cash('margin'),
    feesBps: fees,
    targetProfitMinor: inputs['profitMode'] == 'amount' ? cash('profit') : null,
    manualPrice: '${fields['manual'] ?? ''}'.trim().isEmpty
        ? null
        : cash('manual'),
    rounding: PriceRounding.values.byName(inputs['rounding'] as String),
  );
}

extension PricingOperations on FoundationService {
  Future<String> savePricingCalculation(
    Json inputs, {
    String? id,
    int? revision,
  }) => _operation(null, (actor, store) async {
    if (id != null) {
      final old = await _recordById(id, 'pricing_calculation');
      if (revision == null || old.revision != revision) {
        throw const AppError('Este cálculo mudou. Volte a abrir o histórico.');
      }
      if (old.storeId != null && old.storeId != store) {
        throw const AppError('Seleccione a loja deste cálculo.');
      }
    }
    final mode = label(inputs, 'mode');
    if (!['service', 'food'].contains(mode)) {
      throw const AppError('Escolha um modo de cálculo.');
    }
    FoundationService.requiredText(label(inputs, 'name'), 'Nome do cálculo');
    if (jsonEncode(inputs).length > 200000 ||
        inputs['fields'] is! Map ||
        inputs['ingredients'] is! List) {
      throw const AppError('Verifique os campos e os ingredientes.');
    }
    final fields = Map<String, dynamic>.from(inputs['fields'] as Map);
    int value(String key) =>
        Money.parse(label(fields, key).isEmpty ? '0' : label(fields, key))
            .minor;
    final fees = [
      'tax',
      'payment',
      'commission',
      'platform',
      'fees',
    ].fold<int>(0, (n, k) => n + value(k));
    final margin = value('margin');
    if (fees + (inputs['profitMode'] == 'amount' ? 0 : margin) >= 10000) {
      throw const AppError('As taxas e a margem devem somar menos de 100%.');
    }
    var total = 0, yieldMilli = 1000;
    if (mode == 'service') {
      final duration = quantity(label(fields, 'duration'));
      if (duration <= 0) {
        throw const AppError('A duração deve ser maior que zero.');
      }
      total =
          proportional(value('hour'), duration, 1000) +
          value('materials') +
          value('transport') +
          value('other') +
          value('fixed');
    } else {
      final ingredients = inputs['ingredients'] as List;
      if (ingredients.isEmpty) {
        throw const AppError('Adicione pelo menos um ingrediente.');
      }
      for (final raw in ingredients) {
        final i = Map<String, dynamic>.from(raw as Map);
        FoundationService.requiredText(label(i, 'name'), 'Ingrediente');
        final used = convertMeasure(
          amount(i, 'qty'),
          await _unit(label(i, 'unit')),
          await _unit(label(i, 'purchaseUnit')),
        );
        if (used <= 0 || amount(i, 'purchaseQty') <= 0) {
          throw const AppError('Quantidade do ingrediente inválida.');
        }
        final cost = proportional(
          Money(amount(i, 'purchaseCost')).minor,
          used,
          amount(i, 'purchaseQty'),
        );
        if (cost != amount(i, 'cost')) {
          throw const AppError(
            'O custo do ingrediente mudou. Volte a calcular.',
          );
        }
        total += cost;
      }
      yieldMilli = quantity(label(fields, 'yield'));
      if (yieldMilli <= 0) {
        throw const AppError('O rendimento deve ser maior que zero.');
      }
      FoundationService.requiredText(
        label(inputs, 'productionUnit'),
        'Unidade de produção',
      );
      final extras = [
        'packaging',
        'energy',
        'transport',
        'labor',
        'fixed',
        'other',
      ].fold<int>(0, (n, k) => n + value(k));
      total += proportional(extras, yieldMilli, 1000);
    }
    if (total <= 0) throw const AppError('Introduza um custo maior que zero.');
    if (!PriceRounding.values.any((r) => r.name == label(inputs, 'rounding'))) {
      throw const AppError('Arredondamento inválido.');
    }
    calculatePricing(
      totalCost: total,
      yieldMilli: yieldMilli,
      marginBps: margin,
      feesBps: fees,
      targetProfitMinor: inputs['profitMode'] == 'amount'
          ? value('profit')
          : null,
      rounding: PriceRounding.values.byName(label(inputs, 'rounding')),
    );
    if (label(fields, 'manual').isNotEmpty && value('manual') <= 0) {
      throw const AppError('O preço manual deve ser maior que zero.');
    }
    return _put(
      actor,
      'pricing_calculation',
      {
        for (final key in [
          'name',
          'mode',
          'profitMode',
          'fields',
          'ingredients',
          'productionUnit',
          'rounding',
        ])
          key: inputs[key],
      },
      id: id,
      revision: revision,
    );
  });
}
