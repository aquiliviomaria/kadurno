import 'dart:convert';

import 'package:flutter/material.dart';

String _normalise(String text) {
  var value = text.toLowerCase();
  const accents = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'é': 'e',
    'ê': 'e',
    'í': 'i',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ú': 'u',
    'ü': 'u',
    'ç': 'c',
  };
  for (final entry in accents.entries) {
    value = value.replaceAll(entry.key, entry.value);
  }
  return value;
}

// Local rules: no Internet, model download or change to the product's category.
const _groceryIcons = <(String, IconData)>[
  (
    r'peixes?|pescad\w*|carapau\w*|sardinh\w*|atum|tilapia\w*|bacalhau|cavalas?|marisc\w*|camar\w*',
    Icons.set_meal_outlined,
  ),
  (
    r'pao|paes|padaria|panific\w*|torrad\w*|bolachas?|biscoitos?',
    Icons.bakery_dining_outlined,
  ),
  (r'bolos?|pastel|pasteis|doces?|chocolates?|rebu\w*', Icons.cake_outlined),
  (r'ovos?', Icons.egg_outlined),
  (
    r'frangos?|galinhas?|galos?|pintos?|pintinhos?|aves?|carne\w*|talho|bifes?|bovina|suina|porco|salsich\w*|chouric\w*',
    Icons.kebab_dining_outlined,
  ),
  (
    r'leite\w*|lactic\w*|latic\w*|iogurtes?|queijos?|manteiga|margarina',
    Icons.breakfast_dining_outlined,
  ),
  (
    r'arroz|farinh\w*|cerea\w*|milho|trigo|aveia|feijao|feijoes|amendoim|ervilhas?|grao|graos|lentilhas?|soja',
    Icons.grass,
  ),
  (
    r'massas?|macarrao|esparguete|espaguete|noodles?',
    Icons.ramen_dining_outlined,
  ),
  (
    r'bananas?|macas?|laranjas?|mangas?|abacat\w*|ananas|abacaxi|limoes|limao|papaia\w*|mamao|melancia\w*|uvas?|frutas?',
    Icons.apple_outlined,
  ),
  (
    r'tomates?|cebolas?|batatas?|couves?|repolhos?|alhos?|cenouras?|mandioca|hort\w*|verduras?|legumes?',
    Icons.eco_outlined,
  ),
  (r'oleos?|azeites?', Icons.oil_barrel_outlined),
  (r'acucar|sal|temperos?|pimenta\w*|caldos?|vinagre', Icons.kitchen_outlined),
  (r'cafe|cha|chas|cappuccino', Icons.coffee_outlined),
  (
    r'cervejas?|vinhos?|bebidas? alcoolicas?|sidras?',
    Icons.sports_bar_outlined,
  ),
  (
    r'aguas?|sumos?|sucos?|refrigerantes?|bebidas?|gasosas?',
    Icons.local_drink_outlined,
  ),
  (r'gelados?|sorvetes?|gelo', Icons.icecream_outlined),
  (
    r'sabao|saboes|sabonetes?|champ\w*|shampoo|higiene|dent\w*|pasta de dentes',
    Icons.soap_outlined,
  ),
  (
    r'detergentes?|lixivia|limpeza|desinfect\w*|vassouras?|esfregonas?',
    Icons.cleaning_services_outlined,
  ),
  (r'papel|guardanapos?|fraldas?|pensos?', Icons.layers_outlined),
  (r'fosforos?|carvao|velas?|gas', Icons.local_fire_department_outlined),
  (r'medic\w*|vacinas?|vitaminas?', Icons.medication_outlined),
  (r'racao|racoes|alimentacao animal', Icons.grass),
];

final _groceryMatchers = [
  for (final rule in _groceryIcons) (RegExp('\\b(?:${rule.$1})\\b'), rule.$2),
];

IconData? _recognise(String text) {
  final value = _normalise(text);
  IconData? result;
  var firstPosition = value.length + 1;
  for (final rule in _groceryMatchers) {
    final match = rule.$1.firstMatch(value);
    if (match != null && match.start < firstPosition) {
      firstPosition = match.start;
      result = rule.$2;
    }
  }
  return result;
}

IconData categoryIcon(String category) =>
    _recognise(category) ?? Icons.shopping_basket_outlined;

/// The name is more specific than a general category such as "Mercearia".
IconData productIcon({String name = '', String category = ''}) =>
    _recognise(name) ?? categoryIcon(category);

/// Generic illustrations are separate from the user's product photographs.
String? productIllustration({String name = '', String category = ''}) {
  String? match(String text) {
    final value = _normalise(text);
    String? asset;
    var position = value.length + 1;
    for (final rule in const <(String, String)>[
      (
        r'peixes?|pescad\w*|carapau\w*|sardinh\w*|atum|tilapia\w*|bacalhau|cavalas?',
        'fish',
      ),
      (r'acucar', 'sugar'),
      (r'oleos?|azeites?', 'oil'),
      (r'farinh[ao]s?', 'flour'),
      (r'pao|paes|padaria', 'bread'),
      (r'manteiga|margarina', 'butter'),
      (r'arroz', 'rice'),
    ]) {
      final found = RegExp('\\b(?:${rule.$1})\\b').firstMatch(value);
      if (found != null && found.start < position) {
        asset = rule.$2;
        position = found.start;
      }
    }
    final expected = switch (asset) {
      'fish' => Icons.set_meal_outlined,
      'sugar' => Icons.kitchen_outlined,
      'oil' => Icons.oil_barrel_outlined,
      'bread' => Icons.bakery_dining_outlined,
      'butter' => Icons.breakfast_dining_outlined,
      'rice' || 'flour' => Icons.grass,
      _ => null,
    };
    return _recognise(text) == expected ? asset : null;
  }

  return match(name) ?? (_recognise(name) == null ? match(category) : null);
}

class ProductThumbnail extends StatelessWidget {
  const ProductThumbnail({
    super.key,
    this.photo = '',
    this.name = '',
    this.category = '',
    this.size = 52,
  });
  final String photo, name, category;
  final double size;

  @override
  Widget build(BuildContext context) {
    Widget fallback() {
      final icon = productIcon(name: name, category: category);
      final asset = productIllustration(name: name, category: category);
      const colors = [
        Color(0xFFFFA325),
        Color(0xFF40A777),
        Color(0xFF4488E9),
        Color(0xFFA263E6),
      ];
      final color = colors[icon.codePoint % colors.length];
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(color, Colors.white, .88)!,
              Color.lerp(color, Colors.white, .72)!,
            ],
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: asset == null
            ? Icon(icon, color: color, size: size * .55)
            : Padding(
                padding: const EdgeInsets.all(4),
                child: Image.asset(
                  'assets/illustrations/$asset-icon.png',
                  cacheWidth: 200,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
              ),
      );
    }

    if (photo.isEmpty) return fallback();
    try {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(
          base64Decode(photo),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback(),
        ),
      );
    } catch (_) {
      return fallback();
    }
  }
}
