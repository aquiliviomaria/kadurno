import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadurno/features/products/product_thumbnail.dart';

void main() {
  test('illustrated groceries follow the product name and preserve word boundaries', () {
    for (final example in const {
      'Peixe fresco': 'fish',
      'Carapau': 'fish',
      'AÇÚCAR branco': 'sugar',
      'Óleo 1 L': 'oil',
      'Farinha de trigo': 'flour',
      'Pães frescos': 'bread',
      'Manteiga 250 g': 'butter',
      'Arroz 25 kg': 'rice',
    }.entries) {
      expect(
        productIllustration(name: example.key, category: 'Mercearia'),
        example.value,
      );
    }
    expect(productIllustration(name: 'Peixe fresco', category: 'Óleo'), 'fish');
    expect(productIllustration(name: 'Feijão', category: 'Farinha'), isNull);
    expect(productIllustration(name: 'Farinheira'), isNull);
    expect(productIllustration(name: 'Feijão manteiga'), isNull);
    expect(
      productIllustration(name: 'Produto novo', category: 'Padaria'),
      'bread',
    );
  });
  test('recognises grocery names, accents and plurals without a category', () {
    const examples = {
      'Peixe seco': Icons.set_meal_outlined,
      'CARAPAU congelado 1 kg': Icons.set_meal_outlined,
      'Sardinhas em lata': Icons.set_meal_outlined,
      'Pão integral': Icons.bakery_dining_outlined,
      'pao': Icons.bakery_dining_outlined,
      'Pães': Icons.bakery_dining_outlined,
      'Arroz de 25 kg': Icons.grass,
      'Feijão manteiga': Icons.grass,
      'AÇÚCAR branco': Icons.kitchen_outlined,
      'Óleo alimentar': Icons.oil_barrel_outlined,
      'Ovos frescos': Icons.egg_outlined,
      'Frango congelado': Icons.kebab_dining_outlined,
      'Leite em pó': Icons.breakfast_dining_outlined,
      'Massa esparguete': Icons.ramen_dining_outlined,
      'Bananas': Icons.apple_outlined,
      'Batatas': Icons.eco_outlined,
      'Água mineral': Icons.local_drink_outlined,
      'Café': Icons.coffee_outlined,
      'Sabão em barra': Icons.soap_outlined,
      'Detergente': Icons.cleaning_services_outlined,
      'Carvão': Icons.local_fire_department_outlined,
    };
    for (final e in examples.entries) {
      expect(productIcon(name: e.key), e.value, reason: e.key);
    }
    expect(
      productIcon(name: 'Peixe', category: 'Bebidas'),
      Icons.set_meal_outlined,
    );
    expect(
      productIcon(name: 'Marca desconhecida', category: 'Padaria'),
      Icons.bakery_dining_outlined,
    );
    expect(productIcon(name: 'Salada'), Icons.shopping_basket_outlined);
    expect(productIcon(), Icons.shopping_basket_outlined);
  });
  testWidgets('missing or damaged photos use name then category', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ProductThumbnail(name: 'Peixe'),
              ProductThumbnail(category: 'Padaria'),
              ProductThumbnail(
                name: 'Água',
                category: 'Mercearia',
                photo: 'invalid!',
              ),
            ],
          ),
        ),
      ),
    );
    final image =
        tester.widget<Image>(find.byType(Image).first).image as ResizeImage;
    expect(
      (image.imageProvider as AssetImage).assetName,
      'assets/illustrations/fish-icon.png',
    );
    final bread =
        tester.widget<Image>(find.byType(Image).last).image as ResizeImage;
    expect(
      (bread.imageProvider as AssetImage).assetName,
      'assets/illustrations/bread-icon.png',
    );
    expect(find.byIcon(Icons.local_drink_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('an existing photo takes priority over an automatic icon', (
    tester,
  ) async {
    const photo =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGMAAQAABQABDQottAAAAABJRU5ErkJggg==';
    await tester.pumpWidget(
      const MaterialApp(
        home: ProductThumbnail(name: 'Peixe', photo: photo),
      ),
    );
    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.set_meal_outlined), findsNothing);
    expect(
      (tester.widget<Image>(find.byType(Image)).image as MemoryImage).bytes,
      base64Decode(photo),
    );
  });
}
