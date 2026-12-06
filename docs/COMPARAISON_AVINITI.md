# Comparaison point par point — Agenda Libre vs Aviniti « Time Blocking: Weekly Planner »
(Sources : screenshots officiels du Play Store, dossier C:\Users\Super\Downloads)

| Fonctionnalité Aviniti | Aviniti | Agenda Libre | Statut |
|---|---|---|---|
| Grille time-blocking 7 j, blocs drag/étirer, snap 15/30/60 | ✅ | ✅ | égal |
| Pastilles jour colorées + date | ✅ | ✅ (palette originale permutée) | égal |
| Cases horaires teintées par jour, subtiles | ✅ | ✅ (luminosité normalisée, égalisée) | égal |
| Blocs pleins heure début/fin, texte vertical si étroit | ✅ | ✅ | égal |
| Vues 7 j / 5 j / 3 j (VSD) / 2 j / 1 j | ✅ | ✅ | égal |
| Thèmes (sombre violet néon, clair…) | ✅ (certains Premium) | ✅ 6 thèmes nommés + perso, **tous gratuits** | **mieux** |
| Panneau Tâches / Répartition / Objectifs | ✅ (partiellement Premium) | ✅ + onglet Habitudes, **tout gratuit** | **mieux** |
| Objectifs chiffrés par catégorie + jauge anneau | ✅ Premium | ✅ gratuit | **mieux** |
| Habitudes (série 🔥, record, pastilles semaine) | Premium | ✅ gratuit | **mieux** |
| Récurrence (jour/semaine/mois/année, perso, fin N/date, jours ouvrés) | partiel Premium | ✅ complet gratuit | **mieux** |
| Minuteur focus + to-do du jour | ✅ | ✅ gratuit | égal |
| Rappels par événement + panneau rappels visuel | ✅ | ✅ + styles de notif (ligne/néon/cadran), notif « en cours » persistante, prépa semaine, matin | **mieux** |
| Deux plannings (Toi/Invité) | ✅ payant (cloud) | ✅ local, gratuit, sans compte | **mieux** (offline/RGPD) |
| Verrouillage PIN + biométrie | ✅ | ✅ gratuit | égal |
| Export PNG/PDF, import/export ICS, backup JSON | ✅ | ✅ + recherche intégrée | **mieux** |
| Sons d'app (marimba, cloche, harpe…) | ✅ | ✅ 11 sons synthétisés localement | égal |
| Marqueurs temporels colorés sur la grille | ❌ | ✅ | **mieux** |
| Report des tâches non cochées au lendemain (« reporté ») | ❌ | ✅ | **mieux** |
| Undo après suppression | ✅ | ✅ (Annuler 5 s) | égal |
| Langues | plusieurs | FR + amorçage ajout facile (i18n) | à compléter ( traductions ) |
| Sync cloud / partage en ligne | ✅ payant | ❌ volontaire : 100 % local, aucune donnée envoyée | choix libre |
| Prix | abonnement récurrent | **gratuit, libre (MIT), sans pub** | **mieux** |

## Ce qui manque encore pour « égaler » (et plus) :
1. Traductions complètes en anglais/letton/etc. (amorçage prêt dans lib/i18n.dart).
2. Widget d'accueil (écran d'accueil téléphone) — Android uniquement, à faire au build APK.
3. Glisser-déposer depuis le panneau Tâches directement sur la grille (déjà possible sur PC ; à peaufiner sur tactile).
4. Raccourcis gestuels (swipe) — optionnels, à ajouter avec prudence.
5. Vue « jour » en timeline verticale façon Aviniti (déjà proche : cases bloc colorées).

---

## Idées reprises de l'ancien projet Ezenda (libre, même auteur)

- **Panneau « Maintenant »** (menu horloge ☀️) : prochain créneau + temps libre restant + charge du jour (légère/modérée/chargée) + top 5 tâches ouvertes (★ d'abord).
- **Moteur `lib/engine.dart`** : `computeDayLoad` (charge cognitive, fragmentation, plus grand creux), `nextTimedEventAfter`, `freeMinutesUntilNext`, `topTasksNow` — heuristiques locales portées d'Ezenda, adaptées au modèle PlannerEvent.
- **Widget Android enrichi** : ligne « ⏭ prochain créneau à HH:MM (dans X h Y min) » ou « ⏳ temps libre restant » façon Ezenda.
- **Barre de charge du jour** dans la vue mois (vert/ambre/rouge sous chaque jour).
- **Modèles rapides** dans l'éditeur (Réunion 30 min, Focus 2 h, Appel 15 min, Perso 1 h) + **8 titres récents** en chips.
- **Durées rapides** (+15/+30/+60/+120 min depuis l'heure de début) en chips dans l'éditeur.
- **« Reporter à demain »** manuel : appui long sur une tâche → menu (éditer / cocher / reporter / supprimer).
- **Raccourcis de navigation** : semaine prochaine (+7 j), dans 2 semaines (+14 j) dans le menu de la vue semaine.
- **Saisie rapide naturelle** (`lib/quick_add.dart`) : « dentiste jeu 14h urgent », « réunion ven 14h-16h30 » → jour + heure + durée + priorité + catégorie détectés automatiquement.
- **Priorité ★/☆** sur les événements (triées en premier dans les listes).
- **Gestes swipe** ← → (semaine/jour précédent/suivant), activables dans les réglages.

## Idées synthétisées de Noublipo (liste de courses, même auteur)

- **Boîte de réception rétractable** (`lib/views/inbox_panel.dart`) : panneau latéral fixe à droite sur grand écran (≥ 860 px), tiroir (endDrawer) sur téléphone — bouton 📥 dans l'appbar avec badge du nombre d'éléments, Ctrl+I au clavier.
- **Vide-tête rapide** : champ + gros bouton « + » ; coller plusieurs lignes crée plusieurs éléments d'un coup.
- **Glisser-déposer vers l'agenda** : appui long sur un élément → déposer sur un jour (tâche ce jour-là) ou sur un créneau horaire (planifié à cette heure). Le dépôt retire l'élément de l'inbox (`DragPayload.inboxId`).
- **Réordonnancement manuel** par poignée (ReorderableListView, ordre persisté), suppression par swipe (Dismissible) ou ✕, bouton « Vider » avec confirmation.
