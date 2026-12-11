// ============================================================================
// Couche de suggestion « produit associé » (inspirée des pairings de la liste de courses maison) :
// quand on ajoute un produit alimentaire connu (ex. « Chocolat »), on propose
// d'ajouter aussi un produit qui l'accompagne souvent (ex. « Pain »), dans le
// magasin habituel (ex. Lidl) quand il est enregistré.
// ============================================================================

import 'package:flutter/material.dart';

import 'models.dart';
import 'products_catalog.dart';
import 'sounds.dart';
import 'store.dart';
import 'i18n.dart';

/// Paires « produit → produits qui l'accompagnent souvent » (d'après la liste de courses maison,
/// noms alignés sur le catalogue Kdanz).
const Map<String, List<String>> kProductPairings = {
  'Pâtes': ['Sauce tomate', 'Parmesan'],
  'Riz': ['Sauce soja', 'Huile'],
  'Pizza surgelée': ['Mozzarella', 'Sauce tomate'],
  'Lait': ['Céréales', 'Chocolat en poudre'],
  'Pain': ['Beurre', 'Confiture'],
  'Baguette': ['Beurre', 'Fromage'],
  'Œufs': ['Lardons', 'Fromage'],
  'Café': ['Lait', 'Sucre'],
  'Thé': ['Miel', 'Citron'],
  'Salade': ['Vinaigre', 'Huile', 'Tomates'],
  'Tomates': ['Basilic', 'Mozzarella', 'Oignons'],
  'Poulet': ['Citron', 'Riz'],
  'Steak': ['Poivre', 'Haricots verts', 'Vin rouge'],
  'Saumon': ['Citron', 'Asperges'],
  'Croissants': ['Confiture', 'Café'],
  'Avocat': ['Citron', 'Tomates', 'Oignons'],
  'Pommes de terre': ['Beurre', 'Crème fraîche', 'Persil'],
  'Champignons de Paris': ['Ail', 'Persil', 'Crème fraîche'],
  'Nouilles': ['Sauce soja', 'Gingembre', 'Huile de sésame'],
  'Quiche surgelée': ['Salade', 'Lardons'],
  'Soupe': ['Pain', 'Crème fraîche'],
  'Crêpe': ['Confiture', 'Nutella', 'Sucre'],
  'Glaces': ['Chocolat', 'Fruits'],
  'Gâteau': ['Crème fraîche', 'Fruits'],
  'Céréales': ['Lait', 'Fruits'],
  'Yaourt': ['Miel', 'Fruits', 'Muesli'],
  'Fromage': ['Pain', 'Raisin', 'Confiture'],
  'Vin': ['Fromage', 'Pain'],
  'Bière': ['Cacahuètes', 'Chips', 'Citrons'],
  'Chocolat': ['Pain', 'Lait'],
};

/// Normalise un nom de produit pour la comparaison (minuscules, accents aplatis).
String normProduct(String s) {
  const from = 'àâäéèêëîôöüûùçœæÿ';
  const to = 'aaaeeeeiioouuucaeey';
  var t = s.trim().toLowerCase();
  for (var i = 0; i < from.length; i++) {
    t = t.replaceAll(from[i], to[i]);
  }
  return t;
}

/// Suggestions d'accompagnement de [productName], limitées aux produits qui existent
/// dans le catalogue (catalogue standard + produits personnalisés des magasins).
List<String> suggestPairings(String productName, {List<CustomProduct> custom = const []}) {
  final n = normProduct(productName);
  if (n.isEmpty) return const [];
  List<String>? raw;
  // 1) correspondance exacte (normalisée)
  for (final e in kProductPairings.entries) {
    if (normProduct(e.key) == n) {
      raw = e.value;
      break;
    }
  }
  // 2) inclusion : on garde la clé la plus longue qui correspond
  if (raw == null) {
    var bestLen = 0;
    for (final e in kProductPairings.entries) {
      final k = normProduct(e.key);
      if ((k.contains(n) || n.contains(k)) && k.length > bestLen) {
        bestLen = k.length;
        raw = e.value;
      }
    }
  }
  if (raw == null) return const [];
  final known = <String>[
    for (final p in allCatalogProducts) normProduct(p),
    for (final c in custom) normProduct(c.name),
  ];
  return [for (final s in raw) if (known.contains(normProduct(s))) s];
}

/// Boîte de suggestion : « “Pain” accompagne souvent “Chocolat” — l’ajouter
/// dans votre magasin habituel (Lidl) ? » (choix du magasin s’il y en a plusieurs).
/// Ajoute la suggestion à l’inbox si l’utilisateur accepte.
/// Retourne true si la suggestion a été ajoutée.
Future<bool> maybeSuggestPairing(
  BuildContext context,
  PlannerStore store,
  String addedProduct, {
  String? shopId,
}) async {
  final customs = [for (final s in store.shops) ...s.customProducts];
  final suggestions = suggestPairings(addedProduct, custom: customs);
  if (suggestions.isEmpty || !context.mounted) return false;
  final suggestion = suggestions.first;
  SoundService.instance.playUi('pickup');
  if (!context.mounted) return false;
  // pas de magasin enregistré : on propose quand même d’ajouter le produit seul
  if (store.shops.isEmpty) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title:  Text(T('🛒 Suggestion'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content: Text('« $suggestion » accompagne souvent « $addedProduct » — l’ajouter à la liste ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child:  Text(T('Non merci'))),
          FilledButton.icon(
            icon: const Icon(Icons.add_shopping_cart),
            label: Text('Ajouter « $suggestion »'),
            onPressed: () async {
              SoundService.instance.playUi('confirm');
              await store.addInboxItem(suggestion);
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
          ),
        ],
      ),
    );
    return ok == true;
  }
  if (!context.mounted) return false;
  var currentShopId = shopId ?? store.shops.first.id;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title:  Text(T('🛒 Suggestion'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '« $suggestion » accompagne souvent « $addedProduct » — l’ajouter aussi à la liste ?',
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 10),
            if (store.shops.length > 1)
              DropdownButtonFormField<String>(
                initialValue: currentShopId,
                decoration:  InputDecoration(labelText: T('Magasin habituel'), isDense: true, border: OutlineInputBorder()),
                items: [
                  for (final s in store.shops)
                    DropdownMenuItem<String>(
                      value: s.id,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 10,
                          height: 10,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(color: Color(s.color), shape: BoxShape.circle),
                        ),
                        Text(s.name),
                      ]),
                    ),
                ],
                onChanged: (v) => setState(() => currentShopId = v ?? currentShopId),
              )
            else
              Row(children: [
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(color: Color(store.shops.first.color), shape: BoxShape.circle),
                ),
                Text('dans « ${store.shops.first.name} »', style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child:  Text(T('Non merci'))),
          FilledButton.icon(
            icon: const Icon(Icons.add_shopping_cart),
            label: Text('Ajouter « $suggestion »'),
            onPressed: () async {
              SoundService.instance.playUi('confirm');
              await store.addInboxItem(suggestion, shopId: currentShopId);
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
          ),
        ],
      ),
    ),
  );
  return ok == true;
}
