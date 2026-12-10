# Méthode de traduction FR → X (Kdenza)

## Principe

Le **français est la source de vérité** : tout texte d'interface est écrit en FR dans le code,
jamais traduit en dur ailleurs.

Deux mécanismes :

| Mécanisme | Usage | Stockage |
|---|---|---|
| `T('texte en français')` | 99 % des textes (vues, tooltips, snackbars, données affichées : produits, catégories, thèmes, sons, régions…) | dictionnaire par langue : `lib/i18n_<code>.dart` (`<code>Literals`) |
| `t('clé_nommée')` | textes réutilisés par clé (onglets, menus, notifications) | bloc `'fr'` / `'en'` / `'<code>'` du map `strings` dans `lib/i18n.dart` |

**Repli en cascade** (défini dans `T()` / `t()` dans `lib/i18n.dart`) :
`langue X → anglais → français d'origine`.
→ une traduction partielle ne casse jamais l'app : toute clé manquante retombe en anglais, puis en FR.

Les dates/jours/mois passent par `DateFormat('...', gLocale)` (intl gère la traduction tout seul, ex. « Lun 7 déc » → « Mon 7 Dec »).

## Ajouter une nouvelle langue X (ex. allemand `de`)

```bat
cd C:\Users\Super\Kdanz
py tooling/i18n/scaffold_locale.py de "🇩🇪"
```

Le script :
1. génère `lib/i18n_de.dart` avec **toutes les clés FR actuelles à valeur vide** (template) ;
2. enregistre `de` dans `lib/i18n.dart` (import + `supportedLocales` + `literalTables`, ancres `@@I18N_*@@) — le bouton drapeau cycle alors fr → en → de → fr.

Puis :
1. traduire `lib/i18n_de.dart` (valeurs vides = repli EN/FR en attendant) ;
2. vérifier la couverture :

```bat
py tooling/i18n/cov.py de      # clés manquantes pour l'allemand
py tooling/i18n/cov.py         # toutes les langues
```

3. `flutter test --no-pub` — le test de couverture i18n (`test/zz_integrations_test.dart`) vérifie automatiquement que chaque langue enregistrée couvre tous les littéraux du code ;

## Règles pour garder le système sain

- **Nouveau texte d'UI** → écrire directement `T('texte en français')` (jamais de texte FR nu dans un `Text(...)` / `tooltip:` / `label:`) ;
- **Donnée stockée affichée** (nom de catégorie, produit, profil, région, thème, son, jargon) → garder la valeur FR stockée, traduire **à l'affichage** avec `T(variable)` — ainsi les anciennes sauvegardes restent compatibles ;
- ne **jamais** traduire une clé de stockage (id, `'moi'`/`'invite'`, `'entree'`/`'plat'`/`'dessert'`, ids de zones IANA, patterns intl `'EEEE d MMM'`…).

## Traduire via une IA / DeepL (méthode « un seul JSON »)

On ne fait jamais lire le code à l'IA : on échange UN fichier JSON, puis on vérifie la parité des clés :

```bat
py tooling/i18n/export_json.py de        # -> tooling/i18n/out/fr.json (source) + de.json (à traduire, valeurs vides)
# traduire out/de.json avec une IA ou DeepL (mêmes clés, valeurs traduites)...
py tooling/i18n/import_json.py de tooling/i18n/out/de.json   # -> régénère lib/i18n_de.dart (parité des clés contrôlée)
py tooling/i18n/cov.py de                 # 0 manquantes = OK (valeurs vides = repli EN/FR)
flutter test --no-pub                    # le test de couverture i18n valide automatiquement
```

## Fichiers

```
lib/i18n.dart                  couche T()/t(), supportedLocales, literalTables, repli X→EN→FR
lib/i18n_en.dart…i18n_en4.dart   dictionnaire anglais (référence complète)
lib/i18n_<code>.dart         une langue X (template puis traductions)
tooling/i18n/i18n_lib.py     extraction des clés FR depuis lib/
tooling/i18n/scaffold_locale.py  py tooling/i18n/scaffold_locale.py <code> "<drapeau>"
tooling/i18n/cov.py          py tooling/i18n/cov.py [code] → clés manquantes
tooling/i18n/export_json.py  py tooling/i18n/export_json.py [code] → out/fr.json + out/<code>.json
tooling/i18n/import_json.py  py tooling/i18n/import_json.py <code> <json> → lib/i18n_<code>.dart
```
