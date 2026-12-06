# Kdanz — Visual Time Planner

**Kdanz** est un planner visuel en blocs de temps (*time-blocking*), 100 % libre (MIT),
gratuit, sans publicité, sans compte — toutes les données restent locales sur l'appareil.

Fork libre et amélioré dans l'esprit de Weekly Planner (Aviniti), avec une semaine
entière visible d'un coup, des couleurs par jour personnalisables, des thèmes néon,
une boîte de réception (inbox façon Sunsama/Akiflow), un panneau « Maintenant »,
un widget d'écran d'accueil Android, et des modèles/raccourcis inspirés d'Ezenda et Noublipo.

> Nom interne du package Dart : `agenda_libre` (les imports `package:agenda_libre/...` restent inchangés) ;
> le nom affiché de l'application est **Kdanz** (titre fenêtre, Android, web, widget, exports).

## Lancer le projet

```bash
flutter pub get
flutter test --no-pub
flutter run
```

## Version PC (Windows) de test

```bash
flutter build windows --release
# puis lancer :
build\windows\x64\runner\Release\agenda_libre.exe
```

## Tests

```bash
flutter test --no-pub
```

## Assistant intelligent (hybride, 100 % local par défaut)

- **Saisie en langage naturel** hors ligne (façon chrono.js) : « réviser le dossier client demain matin pendant 2 h », « dentiste jeu 14 h », « réunion ven 14h-16h30 » → jour, heure, durée, priorité et **catégorie auto** (mots-clés : dossier/client → Pro, dentiste → Santé…) détectés localement, instantanément, sans envoi de données.
- **Découpage en sous-blocs** : appui long sur une tâche → « Découper en sous-blocs… » (ex. 3 × 45 min répartis sur les prochains jours, sans chevauchement).
- **Réorganisation intelligente** : vue Jour, bouton baguette magique → compacte les blocs restants de la journée après l'imprévu (durées conservées, jamais dans le passé).
- **Assistant IA optionnel** (désactivé par défaut) : si la saisie locale ne comprend rien, appel à **Mistral (Paris, UE)**, modèle `mistral-small-latest`, uniquement si activé dans Réglages avec ta clé API (stockée localement). Aucune donnée ne sort de l'appareil sinon.
