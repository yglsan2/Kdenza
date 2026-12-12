# Kdenza — Visual Time Planner

> *« Kdenza », comme cadence : un mouvement, quelque chose de rythmé. Parce qu'une bonne
> semaine, c'est avant tout une question de rythme.*

**Kdenza — version 3.0** est un planner visuel en blocs de temps (*time-blocking*), pensé pour les
téléphones Android mais aussi dispo en version PC (Windows). 100 % libre (licence MIT),
gratuit, sans publicité, sans compte : **toutes vos données restent sur votre appareil**.

Je m'appelle **DesertYGL**, je développe Kdenza seul, le soir, entre deux vies. Ce projet
est né d'un constat simple : les agendas classiques vous laissent empiler des tâches dans
des cases ; le time-blocking vous oblige à choisir. Kdenza part de là.

---

## Ce que Kdenza fait (vraiment)

- **Deux façons de voir votre semaine**, basculables d'un switch :
  - **Time Blocking** : une grille horaire où chaque bloc est une tâche que vous posez
    vous-même, à la demi-heure près. Swipe gauche/droite pour changer de semaine.
  - **Calendrier** : la vue agenda classique, avec grandes cases par jour et un
    mini-calendrier dans la 8ᵉ case. Les deux vues sont **synchronisées** : une tâche
    créée dans l'une apparaît dans l'autre.
- **Vues Jour / Semaine / Mois / Année**, avec mini-calendriers façon calendrier classique,
  pastilles de couleur sur les jours chargés, et navigation au swipe sur plusieurs années.
- **Édition rapide d'une tâche** : tap sur un créneau, et la fiche s'ouvre — titre, émoji,
  catégorie (Réunion, Focus, Appel, Perso…), horaires, rappels personnalisables (15 min,
  30 min, ou ce que vous voulez en jours/heures/minutes), sous-tâches, pièces jointes
  (photo, galerie, fichier), pastille de couleur.
- **Saisie en langage naturel** (FR et EN) : tapez « dentiste mardi 14h », « appel dans 30 min »,
  « sport 3x par semaine »… le parseur local comprend le jour, l'heure, la durée, la récurrence,
  la catégorie, le rappel — avec aperçu en direct pendant la frappe. Dictée vocale incluse.
- **Auto-planification intelligente** : les tâches non planifiées se placent toutes seules dans vos
  créneaux préférés (le moteur apprend vos habitudes), sans jamais écraser vos blocs focus.
- **Inbox façon les planners modernes** : un endroit pour vider la tête, puis répartir dans la semaine.
- **Listes de courses** intégrées : produits alimentaires, hygiène, ménage, vos propres
  produits avec émoji et couleur, magasins habituels, et suggestions (« vous prenez du
  chocolat ? du pain avec, chez Lidl ? »).
- **Deux plannings locaux** (Moi / Invité) personnalisables : pseudo, anniversaire avec
  message automatique, coordonnées, contact d'urgence…
- **Partage de planning** : envoyez un code d'invitation, vos invités voient votre dispo
  en lecture seule, commentent, et peuvent même éditer si vous leur donnez le droit —
  les changements remontent **en temps réel** (pratique pour caler une réunion).
- **Rappels géolocalisés intelligents** : « dentiste chez le Dr Martin, rue de Paris » → Kdenza
  calcule le trajet selon votre moyen de locomotion (à pied, vélo, trottinette, voiture…) et vous
  prévient à l'heure de départ, pas juste à l'heure du rendez-vous.
- **Intégrations légères** : liens visio en un clic (Zoom, Meet, Teams) avec tampon de
  récupération après l'appel, calendrier externe (Google, Outlook, Apple) en export/import `.ics`
  et synchronisation CalDAV, et liens GitHub / Linear / Jira : quand le ticket passe « done »,
  le bloc se coche tout seul dans Kdenza.
- **Semaines types, objectifs & routines, factures et anniversaires** : vos rituels récurrents
  en un clic, avec rappels. Statistiques de votre temps, export PNG/PDF/JSON/ICS.
- **Verrouillage par code** optionnel, thèmes néon, sonneries d'alarme personnalisables.
- **Thèmes visuels** (jour coloré, néon, sombre premium avec ombres et dégradés…) et
  **thèmes sonores** (classique, marimba, vibraphone, carillon…) pour les clics et
  glissements — désactivables, évidemment.
- **Packs d'emojis optionnels** : Dev, DevOps, AdminSys, Musique & spectacle…
- **Français et anglais** (dates, jours, AM/PM… tout se traduit), avec détection auto
  du fuseau horaire.
- **Widget écran d'accueil Android** : vos 3 prochains blocs en un coup d'œil.
- **Rappels** avec sonnerie personnalisable (vos propres sons), export JSON / ICS / PDF.

## Captures et philosophie

Pas de tracking, pas de serveur, pas de « compte ». Vous effacez tout avec un bouton,
vous exportez tout quand vous voulez. Le code est là, la licence MIT aussi : faites-en
ce que vous voulez.

## Lancer le projet

```bash
flutter pub get
flutter test --no-pub      # 545 tests
flutter run                # mode dev (PC ou téléphone branché)
```

### Build Android (APK)

```bash
flutter build apk --release
# → build/app/outputs/flutter-apk/app-release.apk
```

### Build PC (Windows)

```bash
flutter build windows --release
# → build/windows/x64/runner/Release/Kdanz.exe
```

## Stack

- **Flutter / Dart** (Android + Windows + web), stockage local (SharedPreferences + JSON),
  `intl` pour les dates, aucune dépendance serveur.
- Nom interne du package Dart : `agenda_libre` ; le nom affiché partout est **Kdenza**.

## Licence

MIT — voir [LICENSE](LICENSE). © 2026 **DesertYGL**.

*Kdenza est un logiciel libre : vous pouvez l'utiliser, l'étudier, le modifier et le
redistribuer librement. Aucune garantie, mais tout mon cœur.*
