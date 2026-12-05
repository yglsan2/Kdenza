# Analyse de Wickely / Weekly Planner — et notre spec « équivalent, mais mieux »

Date : 2026-12-02 · Projet : `agenda_libre` (Flutter, Windows/Android/Web, licence MIT)

## 1. Ce qu'est Wickely / Weekly Planner (constat)

Planner numérique « façon papier » : vue **semaine entière à l'écran**, ajout
rapide de tâches/événements, cases à cocher, page **Notes** séparée, thèmes
et couleurs personnalisables, rappels, récurrence, export PDF (Pro), synchro
iCloud/Google (Pro), verrouillage par mot de passe (Pro).

### Points forts (à conserver)
- **Semaine en un coup d'œil** : toute la semaine visible, zéro friction pour
  ajouter/éditer — « l'agenda papier dans la poche ».
- **Code couleur** par catégorie : séparation vie pro/perso/famille lisible
  instantanément.
- **Cases à cocher** : satisfaction immédiate, suivi des tâches accomplies.
- **Notes libres « à ne pas oublier »** sans date, séparées du calendrier.
- **Personnalisation visuelle** (thème de page, couleurs, polices, début de
  semaine lundi/dimanche) : l'app « devient la vôtre ».
- **Pas d'abonnement** sur l'édition iOS historique (achat unique ~6 USD) —
  mais le Play Store comporte des clones à abonnement abusif (jusqu'à ~50 €/mois).

### Points faibles (constatés dans les avis utilisateurs et tests comparatifs)
- **Paywall** : thèmes, polices, mise en page, synchro, export PDF, mot de
  passe = version Pro. La base gratuite est volontairement bridée.
- **Synchro peu fiable** : synchro manuelle, **doublons** fréquents avec
  Google Agenda, import Google Agenda peu fluide.
- **Récurrence sommaire** : quotidien/hebdo/mensuel/annuel basique, mais pas
  de « 2e mardi du mois » ni de règles fines.
- **Navigation rigide** : défilement parfois bloqué à quelques semaines,
  widget qui ne revient pas à aujourd'hui.
- **Saisie horaire peu pratique** sur téléphone (créneaux de 15/30 min).
- **Bugs** : écran noir au lancement signalé sur certains appareils après
  paiement annuel.
- **Compte obligatoire** sur certaines éditions (wick.app), notifications
  parfois poussées vers SMS.

## 2. Notre spec : équivalent… mais mieux

| Besoin utilisateur | Wickely/Weekly Planner | Agenda Libre (nous) |
|---|---|---|
| Semaine à l'écran | ✅ vue 7 jours | ✅ **7 / 4 / 2 / 1 jour au choix**, numéro de semaine ISO, retour « aujourd'hui » en 1 tap, défilement infini passé/futur |
| Ajout ultra-rapide | ✅ | ✅ tap sur un jour ou un créneau horaire → éditeur direct, titre pré-rempli par l'heure |
| Code couleur | ✅ (Pro pour tout débloquer) | ✅ **catégories illimitées, couleurs libres, 100 % gratuit** |
| Cases à cocher / tâches | ✅ | ✅ tâches sans heure + tâches cochables dans la semaine, triées (en cours d'abord) |
| Notes « à ne pas oublier » | ✅ page Notes | ✅ onglet Notes dédié, cochable, supprimable par balayage |
| Horaires | ⚠️ peu pratique | ✅ **vue Jour en timeline 24 h**, tap sur l'heure = nouvel événement à cette heure, plage début–fin |
| Vue mois | ✅ | ✅ grille mois, pastilles couleur par jour, tap → jour |
| Récurrence | ⚠️ basique | ✅ quotidien (tous les N jours), hebdo (jours choisis, toutes les N semaines), mensuel (jour du mois **ou** n-ième jour de semaine : « 2e mardi »), annuel, + fin après N occurrences ou date de fin |
| Rappels | ✅ | ✅ notifications locales (5 min → 1 jour avant), replanifiées à chaque modif, annulées à la suppression |
| Recherche | ✅ mots-clés | ✅ recherche plein texte titres + notes, résultats datés, tap → édition |
| Copier/déplacer | ✅ copier-coller | ✅ **« Déplacer… » vers n'importe quel jour** depuis l'éditeur |
| Personnalisation | ⚠️ Pro | ✅ **tout gratuit** : 5 thèmes de page pastel (papier/crème/blush/sauge/ciel), couleur d'accent, mode sombre, taille de police 85–140 %, 24 h/12 h, lundi/dimanche |
| Synchro cloud | ⚠️ Pro, avec doublons | ✅ **hors-ligne d'abord, zéro compte, zéro serveur** + **export iCalendar (.ics)** importable dans Google/Apple/Outlook — synchro fiable et manuelle, sans doublon |
| Modèle économique | ⚠️ gratuit bridé + Pro/abonnements clones | ✅ **libre (MIT), gratuit, sans pub, sans achat in-app, sans compte** |
| Plateformes | iOS/Android | ✅ **Android + Windows + Web** (même base de code) |
| Confidentialité | compte requis (certaines éditions) | ✅ données 100 % locales (SharedPreferences), manifeste : aucune donnée ne sort de l'appareil |
| Widget accueil | ⚠️ se dérègle | ✅ (prévu) widget semaine — à brancher en priorité après le MVP |

## 3. Principes UX retenus (et améliorés)

1. **Zéro friction à l'ajout** : un tap = un élément. Pas de formulaire
   interminable : titre d'abord, le reste en options repliables.
2. **La semaine est la maison** : onglet par défaut, aujourd'hui surligné,
   retour instantané à la date du jour.
3. **Le code couleur travaille pour vous** : pastilles colorées dans la
   semaine et le mois, rappel visuel constant de la catégorie.
4. **Cocher = dopamine** : case cochée barrée, tâche envoyée en bas de liste.
5. **Jamais de perte** : tout est sauvegardé localement à chaque action ;
   export .ics pour back-up/partage.
6. **Rien n'est verrouillé** : aucune fonction derrière un paiement — c'est
   la différence structurelle avec Wickely.

## 4. Roadmap

- [x] MVP : semaine/jour/mois/notes/recherche, éditeur, catégories, récurrence, rappels, réglages, export ICS
- [ ] Widget accueil (semaine du jour)
- [ ] Import .ics (ré-import sans doublon par UID)
- [ ] Glisser-déposer un événement d'un jour à l'autre (en plus de « Déplacer… »)
- [ ] Thèmes saisonniers supplémentaires, police au choix
- [ ] Édition collaborative locale (partage de fichier .ics/json)
